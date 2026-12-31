# Save schema (#127)

Design note for the file a play-through is kept in. One JSON document per named save, written by
`gamePlay/GameSave.gd`, in `user://saves/<name>.json`. The single-player screen lists the
directory and plays one; the Save Game screen writes a slot and leaves the game.

**Status:** implemented for position, where the play-through has been, what it has marked, who
its actions have moved out of the module and who they have killed, and what it has done to its
character, the character document and the
world's item instances. The instances are the game's own now: a new game materialises the module's
provisions into them (#125) and the inventory page shows and uses what the character carries
(#126, `ScriptsAndState.md` §9). Output history, the state of a fight in progress and
provision-drawing bookkeeping are not in this save.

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

A character is initial state in the same way — the game reads one document when it starts, and
this save carries a copy of it as it stood rather than the character itself — and what differs is
whose it is and what it is for. A module is the world a game is played in; a character is the
player's own, taken from game to game. So the character's file *is* the character, and this save is
one checkpoint of a play: the world's state, and the character as that checkpoint had them
(`CharacterSchema.md`).

## Every entity's mutable state

The rule this document follows, stated by the player on 2026-12-31: **a save carries every entity's
mutable state, and an entity's immutable state stays in the module.** What a thing *is* — its name,
what it weighs, which definition it is — is the module's and is never copied here; what play can
change about anything is here and nowhere else. So a save is not a snapshot of the world: it is the
difference the play-through has made to it, which is why a save with an empty `flags` and an empty
`moves` opens on the module document itself.

| the entity | what play can change, and where it is kept | what it cannot, and where that lives |
| --- | --- | --- |
| the character | `character_state` — `{ hp }` today, and where any second current value would go: a statistic play moves, or a flag that is theirs | the sheet and the character's own values, the ceiling a heal stops at (`health_max()`, derived from them), the name and the id |
| a person the module places | where they are and that they are dead (`moves`); a flag about them — theirs by q3, and in `flags` today because the module does not yet declare whose it is (q3); **hit points, decided and not built (q2)**; what they carry, not modelled yet (q2) | the tag, the blueprint, the conversation, and the words the placement puts over them |
| a place | `visited` (`places`) | the space's id, its own text, and the ways on |
| a thing | the `instances` record — `quantity`, `charges_current`, `equipped`, `container_contents`, `placement` — and `uses_current`/`uses_max` for what the character carries | its definition: the name, the words, the weight (`economy.weight`), the cost |
| the world | `flags` — a fact that is nobody's in particular: which way the party chose, how far an authored quest has come | everything the module document states: a world is initial state and is never rewritten |

Two things about that table are worth more than the table. `visited` is not bookkeeping: an arrival
action guarded `visited: false` fires **once** because the save keeps the mark (`ARIEL_E9`'s arrival
is one), so a place's mutable state is load-bearing exactly as a person's is. And the last row is
the one the save does not yet hold apart: a flag is the state of the entity it is *about*, and
`flags` is the **world's** block only for a fact that is nobody's in particular — while today every
flag the module writes lands there whichever entity it is about, because the module does not yet say
whose a flag is — the way for it to say so is written and unbuilt (`ModuleSchemas.md` §3, "The flags
subschema"). A save can only follow the module here, so the missing half is the module's
(q3).

The rule is also how a new state finds its home rather than a new block: the author's breakable
things already carry hit points and hardness the source stated and nothing reads yet (#128), and when
a bash can take them, what is left of the thing — or that it is broken outright — is the `instances`
record's next field, the way a person's hit points are the record q2 decides and a second current
statistic would be another field of `character_state` beside `hp`. The save is shape-driven that way
throughout: one block per entity, and a new fact about that entity is a field of its record rather
than a block beside it.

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
  "places": [
    { "region": "Realm of Tempestia", "location": "Island of Sorrows",
      "space": "Boat_000", "visited": true },
    { "region": "Realm of Tempestia", "location": "Island of Sorrows",
      "space": "Deck_000", "visited": true }
  ],
  "flags": { "WeMet": 1 },
  "moves": [
    { "person": "p1_F7_injured_animal", "to": [], "dead": true }
  ],
  "character": { "id": "gandalf", "name": "Gandalf", "profession": "Wizard",
                 "system": "OPEND6", "player_abilities": [ ... ],
                 "player_capabilities": [ ... ], "inventory": [ ... ] },
  "character_state": { "hp": 34 },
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
- **place** names region and location by display name — the names the module's `ChangeLocation`
  action uses — and the space by its id, which is what a choice's `goto` names. The game matches
  all three without case.
- **places** is what the play-through knows about the places it has been in: one record per place,
  `{ region, location, space, ... }`, keyed exactly as `place` is and matched the same way. The
  state is the world's rather than the character's, which is why it is here and not in the
  character document. The record is the place's own, so a later piece adds a field to it — what
  has been taken from it, whether a thing here has been opened — instead of a list of its own
  beside this one;
  what a place carries today is `visited`, a flag the game sets on every space it shows.
  A place's record is a set and not a path: leaving a space does not take it out, nothing records
  an order, and nothing records how often. A space is recorded when it is shown, whatever brought
  the player there — a move, a choice that crosses to another location, a `ChangeLocation` or opening
  a save — so a space a journey only passes through, an older document's `ChangeLocation` room, is
  never recorded. Nothing reads a place's state to decide anything yet: what a
  space does the first time and what it does after is the module document's to say
  (`ScriptsAndState.md` §4 q8).
  The list is optional, the way `player` is: a save written before the game kept one has none and
  loads, and its record then holds the single space it opens on. An entry naming a place this
  module no longer has is passed over on load rather than refused — the save is read without the
  module, and a play can go on without the record of a place that is gone.
- **flags** is what the play-through has marked: `{name: number}`, one entry per `SetFlag` action
  a space ran (`ScriptsAndState.md` §2). It is the original's `SetLocalInt(GetPCSpeaker(), …)`,
  which the engine kept on the player's own object because a module has nowhere else to put it —
  and the note's §4 q1 asked whether a flag is the character's: **it is not**, because the
  character document is a sheet and an inventory rather than a play-through's memory, so a flag
  rides here beside `place`. A flag nothing has set is not written, so a name in this block
  is a name the play-through set, and a condition asking after a flag the block does not hold gets
  the 0 the module's own `GetLocalInt` would have answered with. Values are whole numbers, which
  is what a condition compares against.
- **moves** is one record per action that changed where somebody is, in the order they happened: one
  `{person, to}` per `MovePerson`, and one `{person, to, dead}` per `KillPerson`.
  `person` is the tag the module placed someone under — the same handle a condition names, and the
  one the original's own scripts look a person up by — and `to` is `[region, location, space]` for
  a person sent to a named space, or `[]` for a person the play-through has taken out of the module
  altogether, which is what the source's `EscapeArea` comes to. **`dead` says which of the two it
  was**, and it is the one field a departure may not have: `true` where an action killed them
  (`ScriptsAndState.md` §8), absent where they walked off. `to` is `[]` either way — a death is a
  way of being out of the module rather than a place in it — and the field is here rather than a
  second list beside this one because the module is initial state and this list is what a
  play-through has done to the people in it: a death is one of those acts, and one list of them
  keeps the replay one mechanism. The move is kept as the fact it is
  and **replayed onto the module document on load** rather than the document being rewritten: the
  module is initial state, so putting the people back is making the same moves again in the same
  order — and a record that says `dead` is replayed through the same `_kill_person` the action
  runs, so a death reloaded is a death and not a person who merely walked off. A move the module
  cannot make — a person it no longer places, a place it no longer has — is passed over with the
  person left standing, the way a place record naming a missing place is,
  and only moves that happened are recorded: a move naming nobody is a record of nothing, and the
  save refuses to keep less of the play-through than it holds.
- **character** *is* the character document (`CharacterSchema.md`), embedded verbatim: the
  character's identity, the game system its sheet is written in, the sheet itself — the template's
  own fields, every `Char_Ability` that is the character, and every `Char_Capability` that they
  can do, including `uses_current`/`uses_max`, so charges survive — and the item instances the
  character carries. Values keep the type they were stored with; imported scores are strings and
  the game `int()`s them. A save written before the ability/capability split holds a
  `character_version` of 1 and one list; it is read through `CharacterDocument.normalize()` like
  any other, which is what lets the saves already on disk still open. It is embedded rather than
  referenced so a save is one file that can be reloaded on its own, and it is the same
  document `user://characters/<id>.json` holds — which is the character, where this block is the
  character **as this checkpoint had them**. A save is a checkpoint, so playing an old one rewinds
  the character as well as the world, and the file is what a new game starts from. A play that ends
  hands its character back to that file (`CharacterSchema.md`, "The file is the character; a play
  borrows it"), guarded so that finishing an older checkpoint cannot replace a character later
  sessions have moved on — and nothing writes that hand-back yet, because nothing in play changes a
  character until #125 and #126. What a play-through does to the character without changing the
  character is in `character_state`, below, and no longer in this block: a fight used to spend
  `Health` here, which made a wound part of what a checkpoint rewound.
- **character_state** is what the play-through has done to the character that is not on their sheet:
  `{ hp }`, the hit points a wound has spent — what a conflict took off them, and what a space whose
  own words say the player was hurt took off them too (`DamagePlayer`, `ScriptsAndState.md` §8) —
  both through the one function that writes this number (`Game._spend_hit_points`), so nothing
  spends a hit point without writing the box a player reads. The two healths are different things. `Health` in
  the character block above is the character's own value — what their `CO` comes to, and the most a
  fight may bring them back to (`health_max()` in `globalScripts/playerCharacterTemplate.gd`) —
  while a wound belongs to this play-through, so it is kept here beside `flags` and for the same
  reason: the character file is the player's and travels from game to game, and a character who was
  beaten should not arrive at the next game wounded (`CharacterSchema.md` q10). The game seeds it
  when it settles a character onto the singleton (`Game._start_character_state()`), from this block
  where the save has one and from the Health the sheet carries where it does not — so a save written
  before the game kept hit points of its own resumes at the wound that save wrote into the sheet. The
  hand-over to a conflict is the state itself and not a copy of it (`PcConflictStats`), so damage a
  fight deals is written here and travels to the next space with it — a room's own wound is that
  same number, not a second one beside it. **0 hit points here is a dead play-through, and nothing
  is written for it**: death is this number and nothing else — no flag, no space of its own — so a
  character is dead when this block says 0 and a revival is the number back above 0, which is what
  a game with more than one player needs (`CharacterSchema.md` q10, `ScriptsAndState.md` §8). Both
  ways of spending hit points stop at 0: the room's own words through `Game._spend_hit_points()`,
  a fight's turns through `PcConflictStats.take_damage()`, so a blow that lands harder than what is
  left leaves 0 and not a negative number. The block is optional like
  `player`, and an empty one is read the way an absent one is: the character starts whole.
  A block of its own **beside** this one is where the other side's condition goes — the same kind of
  state, one person over rather than the character, and keyed by the person because that is who it is
  about — decided 2026-12-30 and not built (q2).
- **instances** are the **world's** placements, following `ItemSchemas.md` §5:
  `{ id, definition_id, source_module, quantity, charges_current, equipped,
  container_contents, snapshot, placement }`. `placement` is one of
  `{ holder: "space", region, location, space }` or `{ holder: "instance", instance: <id> }`.
  Instance ids are unique within a save, which is what a container placement refers to. What a
  character carries is not here: the character is its own container, so those instances live in
  the character document's `inventory`, and `holder: "character"` is refused wherever it
  appears.
  A world instance is read by the module the save names: it was placed from that module's
  provision, its `source_module` is that module, and its definition is the module's
  (`Game._item_definition`) — which is why it carries no `snapshot` while it stands where the
  module put it. A thing gains one by being picked up: the copy `ItemSchemas.md` §5 gives it is
  taken as it leaves the module, and the carried thing is read by that copy rather than by what
  the module says now (`Game._definition_of`, `CharacterSchema.md`'s inventory bullet). So the
  `character` block above is where a save keeps what the character owns — each thing as its own
  definition — and it is that which lets a save resume in a module that has never heard of a thing
  picked up in another one. A thing the character puts down lies in a module's room and states
  that module, whether or not it came from one (`Game._placed_record`); what it *is* is still the
  copy it kept, so a world instance may carry a `snapshot` of its own — what a thing taken off a
  module's floor and put back down again does.

## Validation

`GameSave.validate()` is strict about what the game reads and tolerant of unknown keys, so a
later schema can add fields without breaking this build. `save_version` newer than the build
supports is refused. Problems carry JSON paths and every problem is shown, not just the first.
A save that fails to parse, validate, resolve its module or its place stops play at the message:
the game offers no options, so nothing is half-loaded.

## Save and load in the game

- `Game.get_save_state(name)` captures the module reference, the current place, the character
  singleton, the instance list, the flags the play has set, the moves it has made and the hit
  points it has left the character. It refuses when no module or place is loaded.
- `Game.load_game_save(path)` validates, resolves and rebuilds the module graph, restores the
  character onto the singleton — and then its hit points, because a save written before the game
  kept them has the wound on the sheet and the sheet has only just been applied — and renders the
  saved space **without running its action**: loading a save on a die-roll or conflict test must
  not reroll or restart it, and a room whose action takes hit points off the player must not take
  them a second time (`DamagePlayer`, `ScriptsAndState.md` §8).
- The place is tracked through every move: `change_node()` for every choice, including one whose
  `goto` names a space in another location — that is a crossing, and `change_node` sets the
  destination place before it renders — and `_relocate_to()` for a `ChangeLocation`. Either way the
  destination location's spaces become `nodeArray`, which is why a "resume" option in the
  destination now resolves there.
- The state of a place is kept as the space is shown: `Game.show_space()` is the one place a space
  reaches the screen, so that is where `Locale.visited` is set. It is set before the autosave is
  written, and the game's own save therefore carries the arrival that wrote it.
  `Game.place_states()` collects the records by walking the module tree — the whole tree is built
  when the module is read, so the walk is complete — and `Game._restore_place_states()` marks each
  space a save's record carries. Opening a save marks the space it opens on as well; a game that has never
  been in a save gets an empty set and fills it as play goes. `test_scripts/visited_test.gd`
  drives that by playing — a space marked as it opens, a mark surviving a move, the autosave
  carrying the set, a place restored that the game does not open on, and a save with no list or a
  place the module has dropped both still opening — and `game_save_test.gd` holds the document's
  round trip and what it refuses.
- What the play has marked and moved is restored the same way, and read the same way: a save that
  carries no `flags` or no `moves` — every save written before the game kept them — loads with an
  empty set and the people where the module puts them, so the module document alone is what such a
  save opens on. Reading a module is a play-through beginning, so the game clears both when it
  reads one (a new game, or a save about to be restored into it) and then puts the save's back:
  `load_game_save()` takes the `flags` block as it stands and replays the `moves` in order through
  the same `_move_person` a `MovePerson` action uses — and a record that says `dead` through the
  same `_kill_person` a `KillPerson` action uses — so a person is put where the save says by the
  move that put them there, and one the play killed is dead rather than gone.
  `test_scripts/dog_test.gd` plays that out — the dog's `SetFlag` in a
  save, its escape in another, the kill ending's death in a third, and a save taken mid-conversation
  that still finds the animal in the scrub — and `state_test.gd` does it against a module written
  for the test, both `MovePerson` forms included, and the stale records a module that changed under
  a save leaves.
- `Game.show_space()` writes the autosave, once the game is up: `autosave_armed` is set at the end
  of `_ready()`, because the space a game opens on is rendered while the character is still being
  settled onto the singleton, and a save written then would record one with no id and no system.
  `GameCurrent.autosave_session()` writes it and never touches `current_save_path`.

## Not here yet

- Provision-drawing bookkeeping: which of a space's `provisions` each instance came from. The
  instances themselves are here, and a new game lays one out per provision (`ScriptsAndState.md`
  §9); what is not written is *why* one is there, which is how a game that is loaded rather than
  begun knows not to lay them out again — the save's `instances` is the truth for it.
- Writing the character back out to the character file. The save keeps the changed character —
  sheet and inventory — and leaves the file it was read from alone; `CharacterSchema.md`'s "the file
  is the character; a play borrows it" still holds. Splitting a stack, a container inside a carried
  container, weight and capacity, and one thing to a slot are not here either.
- Output/chat history, and a fight's own state, if they are to persist. History is real for the
  play-through — the game records every response it shows in the `History` singleton, and the
  history viewer pages through those same responses — but nothing writes it into a save, and a
  new game or a loaded save starts with an empty history. A conflict is not resumed either: what a
  fight leaves on the character is `character_state` and what it leaves on the other side has a home
  decided and no code in it yet (q2), while whose turn it was, how many rounds have passed and the
  fight's own bookkeeping are not written at all, so a save taken mid-fight opens on the space the
  fight started in.
- What has happened **to** the things in the world, which is the same kind of state a place now
  carries: nothing records a condition *on* an occupant — a space's `occupants` are carried from
  the module verbatim, and what a play-through changes about them is a `moves` record (where they
  went, or that they are dead) and, for having met someone, a flag. Where an occupant's condition is
  to go is settled and not built: **with the person**, in a block beside `character_state`, and not a
  field on the placement (q2). And an instance records no condition beyond `quantity` and
  `charges_current` either, so an open chest or a broken thing has nowhere to be said, and an
  instance is where that would go. Both are `ScriptsAndState.md` §4 q8's other half.

## Open questions

| # | question |
| --- | --- |
| 1 | A multiplayer session has several characters and one save; this document carries one `character` block. When that arrives it becomes `characters`, with a `save_version` bump and the reader keeping the old shape as a single participant (the way `ItemDocument._normalize` lifts the old items file). `character_state` would go with it — its hit points are that character's play-through, not the game's. |
| 2 | A fight is not resumed, and the other side's condition had no home. **Answered (2026-12-30): the condition travels with the person, in a block of its own beside `character_state`.** "i would like to be able to flee and come back, and have the NPC in the same condition as was left. i would like to save the game, and restore another time and have the npc in that same condition, and it (s)he moved from one place to another, that (s)he be in the place (s)he moved to" (the player, 2026-12-30) — a wound that outlives the fight that dealt it, and the whole of why this block is wanted. It is keyed by the person's tag, the same handle a condition names and `moves` already uses, and written **as it stands** the way `flags` is rather than as an ordered log the way `moves` is; a person the block does not hold is as the module places them, so every save written before it loads as it always has. **Not a field on the occupant in `places`**: a place's record is keyed by place and a person who moves is what `moves` exists for, so a condition kept on a placement would have to be carried by every move that changes one, and a space's `occupants` are the module's own words. Death stays `moves`' `dead` and is not said a second time here. What the block holds today is `{ hp }`; what a person *carries* is not in it — "it is possible that those npc have inventory, which we can deal with later" (the player, 2026-12-30) — and a record being one person's, that arrives as a field added to it rather than a second block put beside it. The location half of the requirement is **already met**: a person who moved is restored where they moved to, because a move is replayed onto the module in order ("Save and load in the game", below). **Building it takes two things:** a fight writing the opponent's number through as each blow lands, the way the player's own is written through on every blow (`PcConflictStats.take_damage()`), which is what makes a save taken mid-fight carry the live number; and `Game._opponent_for()` reading the block where the play-through has a record and the fight definition's `fight.hp` where it has not, so a fight re-entered starts the person as they were left. **None of it is built yet**, and it does not make a fight resumable: whose turn it was and how many rounds have passed are still not written, so a save taken mid-fight still opens on the space the fight started in with the other side merely carrying their wound. Nor does it settle what a *defeat* leaves behind — no fight marks its loser dead (`ScriptsAndState.md` §8, "Dead, not gone"), so an opponent whose number reached 0 stands there at 0, and whether a beating is a death is a question this row does not answer. |
| 3 | Is a flag anyone's? **Answered (2026-12-31): a flag is the state of the entity it is about, and `flags` is the *world's* block for a fact that is nobody's in particular** — which way the party chose, how far an authored quest has come. "it seems silly for a module designer to make a global flag `iTalkedToSebastian` … 1) if we have multiple players, the flag may mean `any one of the players has talked to sebastian` … 2) if it is not the state of a player, it could be a state of sebastian instead of being a state of the world" (the player, 2026-12-31). Nothing is lost today — every flag the module writes is kept, and the source kept them one map too (`SetLocalInt(GetPCSpeaker(), …)`, on the player, a module having nowhere else to put it) — but nothing says whose a flag is, and this module shows the cost of that: `nFirstTimeTalked` is set by **two** conversations, King Alanso's and the plot mirror Katana's, so one number is two people's state at once and talking to either satisfies the other's conditions — the source's own conflation, carried faithfully. Neither can the tool supply the subject. Where a script runs is *evidence* — Sebastian's own dialogue sets `iTalkedToSebastian` — and it also misleads: the same dialogue sets `iGoneToBoat`, which is the party's progress rather than Sebastian's, so a setter is not a subject. The subject has to come from one of two places, as the player puts it: **the game's own facts**, which no author writes (a place having been visited is one, and it is already `visited`), and **the module's authored ones** ("did the party decide to join forces with the evil one, or fight him?"), which the document must therefore be able to attribute. The shape that question takes — `SetFlag` naming what it is the state of (a character, a person the module places, a place, an instance, the world), and whether such a flag then lives in that entity's own record (q2's block for a person, the place record for a place) or stays in the world's map keyed with its subject — is the module's own, and it is settled there (2026-12-31): **the module declares whose each flag is.** `ModuleSchemas.md` §3, "The flags subschema", writes it — a `flags` section whose records are `{name, of}`, `of` spelling the subject as `<kind>:<name>` (`character`, `occupant:<tag>`, `space:<id>`, or `world`), declared once per flag rather than at each use so that one flag named in a dozen conditions cannot be split in two by a typo, with a flag nothing declares left the world's — which is what every flag a converted module states is today, and so what everything this document reads today means. Where the number is then *kept* is this document's half of the same rule, and it follows from the table above: the world's in `flags`, the character's in `character_state`, a person's in a record of their own beside their condition (q2), a place's in the place record. **None of it is built**: every flag still lands in `flags` whichever entity it is about, and the module declares none yet, so both halves are to come — a document that can say whose a flag is, and a save that keeps it with them. In a session with several players (q1) the difference is not academic: `iTalkedToSebastian` in the world's block means "one of them has talked to him", while Sebastian's own state would say whose the talk was. |
