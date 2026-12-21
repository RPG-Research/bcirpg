# Scripts and state

Design note for what a module *does* rather than says: what a space remembers between visits,
what a line of dialogue changes, and how a person or a thing comes to be somewhere else. It
lives here because none of it belongs to one file. The original's behaviour is in scripts a
module document cannot carry, the places it acts on are the document's
(`Phase2/Godot_Toolset/Documentation/ModuleSchemas.md` §4), and what has already happened is a
save's (`SaveSchema.md`). It is written to be done in pieces, each working before the next is
added.

**Status:** piece 1 of five is implemented — the converter writes who and what the original
placed in a space (`Phase2/Tools/nwn_to_module.py`; `spaces[].occupants` and
`spaces[].provisions`, and the definitions they name in `items.item_definitions` and
`creatures.creature_definitions`), and `test_scripts/module_placement_test.gd` holds it (28
checks). Nothing reads the records at play yet: the game carries a space's `provisions` onto its
`Locale` and ignores the rest, so a converted module plays as it did before. Pieces 2–5 are
plan, and the shapes they need are §4's open decisions.

Related:

- `Documentation/SaveSchema.md` — what a play-through has become: instances, placement, history
- `Documentation/CharacterSchema.md` — the character, and the kit a character starts with
- `Phase2/Godot_Toolset/Documentation/ModuleSchemas.md` — the module document; §3 is the two
  definitions sections, §4 the placement fields this note writes into
- `Phase2/Godot_Toolset/Documentation/ItemSchemas.md` — the definitions a placement names
- `Phase2/Tools/nwn_to_module.py` — the converter, and the run that reports what it read
- Issues #125 (place items in spaces, grant and remove them), #126 (an inventory), #127 (the
  save owns instances)

## 1. What the original does with a script

The source module carries its own scripts: 53 compiled `.ncs`, and the source of 55 of them
(two, `calibanfruitpath` and `calibantreef6`, ship as source only). What the author wrote can
therefore be read rather than guessed, and it is small. It sorts into five kinds:

| kind | the source's own line | what it does |
| --- | --- | --- |
| a flag on the player | `SetLocalInt(GetPCSpeaker(), "WeMet", 1);` — `meetdog` | records that something happened, on the character rather than on the world |
| a condition on a line | `if (!(GetLocalInt(GetPCSpeaker(), "WeMet") == 1)) return FALSE;` — `metdog` | hides an option until the flag is set. `b11journalscript` gates on `HasItem(GetPCSpeaker(), "b11PlotJournal")` instead: an option shown only while a thing is carried |
| a thing's state | `ActionDoCommand(SetLocked(OBJECT_SELF, GetHasInventory(GetObjectByTag("castleKey")) ? FALSE : TRUE));` — `b11chestscript`, "Allows the chest to be opened, ONLY if the player has the correct Key" | a chest or door that opens only with something |
| a person moved | `AssignCommand(oTrinculo, ActionForceMoveToObject(oBeachWP));` — `p1i3s_t_wlk_away`, "// Trinculo heads back to the ship" | someone walks off, or arrives. `p1i3s_s_wlk_away` moves the sailor to the same waypoint; `ariel_e9` starts a conversation when the player comes near |
| a thing happening | `ApplyEffectToObject(DURATION_TYPE_INSTANT, eDeath, OBJECT_SELF)` — `deaddog_f7`; `ActionSpeakString("Choose your next words wisely, Trinculo..")` — `p1i3scrpt_sailor`, on the sailor noticing the player | a death, or a line said with nobody to hear it as a conversation |

Two things about the source are worth stating plainly, because they shape everything below.

**Nothing in Tempest fires on entering a place.** All 21 area files carry no event at all:
every `On*` field is empty. What the author wrote hangs on a creature, on a thing, or on a line
of a conversation — never on a square, and (except Sebastian's `p1d10seb_onheart` and
`p1d10seb_onspawn`) never on a blueprint either: every other creature carries the engine's own
defaults, `nw_c2_default*` and `x2_def_*`, which are NWN's behaviour rather than this module's.

**State here is "what has happened to me".** Every flag the author set is on `GetPCSpeaker()` —
`WeMet`, `nFirstSpokenWith`, `iTalkedToSebastian`, `SR_Init` — and not one is on a place or on
the world. The one piece of world state is a thing's: whether a chest is locked, which the
chest's own script decides from what the player carries.

## 2. The document says what is here

Piece 1 is the converter writing the source's placement into the module document, so that the
later pieces have something to act on. A space now carries two records beside its text:

```json
{ "id": "The_Great_Hall_hub", "action": "ShowText", "action_params": [],
  "text": "You are in The Great Hall. … Here: King and Katana. …",
  "options": [ { "label": "Talk to King", "goto": "The_Great_Hall__fixed_alanso_e00" } ],
  "provisions": [
    { "id": "jailchest",
      "contents": [ { "id": "nw_it_mpotion021" }, { "id": "nw_it_mbracer007" } ] } ],
  "occupants": [
    { "id": "KingAlanso", "creature": "nw_noblmale", "name": "King",
      "conversation": "fixed_alanso" } ] }
```

The rules, and where each comes from:

- **A thing placed in a space is a provision**, and its shape is the one `ModuleSchemas.md` §4
  already states: `{id, quantity?, contents?}`, held by the space it is in. A container's
  contents nest: what is in the chest is inside the chest, not listed beside it. A person
  carries things the same way (`occupants[].provisions`), which is the same relation the
  character schema gives a character's starting kit: a holder, and what is held.
- **Who is here is its own list**, because a person is a placement and not a definition:
  `occupants` says where someone stands, and what they *are* is in `creatures` beside `items`.
  An occupant is `{id, creature, name?, conversation?, provisions?}` — the tag the module placed
  them under, the blueprint they were placed from, what a player is shown, the dialogue they
  carry, and what they hold.
- **A person is defined as well as placed, and that section is new.** `items` can hold a
  definition nothing places — the castle key — and before the creatures section a person's could
  not, so the module's six own creature blueprints had nowhere to go. They have one now, and the
  difference between the two sections is only the noun: `creatures.creature_definitions` takes
  the same `{id, name: {default}, description}` shape, the same id alphabet, and the same rule
  that a definition may stand unplaced.
- **A person's id is the tag as the module writes it** (`TRINCULO`, `SAILOR`,
  `p1_F7_injured_animal`), because that is what the original's own scripts look a person up by:
  `GetObjectByTag("TRINCULO")` is the move that walks Trinculo off the shore. A **definition's
  id is folded** to the alphabet the item schema gives a machine key (`b11plotjournal`,
  `sebastianskey`, `p1d10sebastian`), because module text refers to items by it.
- **Definitions are written for everything the module places or names, and the module is
  self-contained.** Its own six item blueprints — placed or not, since the castle key is shipped
  for a script to look up and never put in a room — the eight containers it places, and its six
  creature blueprints, five of which no placement in the source names. Then everything else
  anything references: 14 stock item blueprints, named by 16 of the 27 placement records, and 11
  stock creature blueprints, named by **every one of the fourteen creatures an area places
  here** — the author renamed stock appearances rather than authoring creatures. A module may not
  name a definition it does not hold, so each of those 25 is copied into it under the source's
  own resref, the only handle such a blueprint has. Where the source says nothing about the
  blueprint — 13 of the 14 items and all 11 creatures — the copy is nothing but an id, and the
  run counts those for the author rather than coining names out of NWN's palette.
- **A name is written only where the module gives one** — a placement's `LocalizedName`, a
  placeable's `LocName`, a blueprint's first name, and only where it is not the tag read back.
  Five of the 28 item definitions are named (Sebastian's Rage, Sebastian's Key, Odd Journal,
  Sebastian's Items, and the Wax Seal, which the source names on the placement of a stock ring)
  and 23 are not; all six of the module's own creature definitions are, because a `.utc` carries
  a first name and the author filled it in, and none of the eleven stock ones is. The run says
  which, either way.
- **The blueprint's words go on the definition and the placement's on the placement.** An
  occupant carries `name` and `conversation` where the area supplies them — the author typed
  `Trinculo` over a stock appearance, or gave the placement its own dialogue — and the one
  person the converter puts in an area by his blueprint carries neither, because the blueprint is
  the only word on him and the definition already holds both. This is the answer §7 q6 of
  `ModuleSchemas.md` asks for on the item side.
- **The source's own numbers on a placed thing** — cost, stack size, charges — are not carried:
  the document declares one game system, and the items subschema's units are undefined (#122).
- **The words and the records come from one reading**, in one pass, so they cannot disagree:
  the hub's "Here: …" is written from the same three lists the occupant records are. The test
  checks that rather than assuming it.
- **What is not written**: scenery — a fruit tree, a bed — which the text still reads from the
  props as it always has; and a door or placeable that carries a conversation, which is already
  an option, or a way on. A record is for what a later piece will act on.

As the run reports it: **15 people** standing in spaces, and **27 things** placed — 18 inside
five containers, 3 more containers empty, and 1 on a creature (the creature the module never
named, in the mushroom grove, carrying a packet of creature loot). Against them, **28 item
definitions** — the 6 blueprints the module ships, the 8 containers it places, and 14 stock
blueprints it defines its own copy of — and **17 creature definitions**, 6 shipped and 11 stock.
Nothing dangles: every placement and every occupant names a definition its own section holds,
and the run reports no caveat. The hub text still says all of this in words; piece 2 is what
stops it being written twice.

## 3. The five pieces

| # | piece | what it changes | status |
| --- | --- | --- | --- |
| 1 | What is here | the module document: who and what the original placed (§2) | implemented |
| 2 | The words come from the records | `ModuleDocument.gd` carries occupants onto the `Locale`; the hub's "Here: …" and a person's line are built from what the space holds, so a line stays true after someone has moved | plan |
| 3 | A line changes something, and an option can require it | an option gains a condition — a flag set, a thing carried — and a space gains a `SetFlag` action beside the seven the game already dispatches; the flags themselves are the save's (or the character's: §4 q1) | plan |
| 4 | People move, and leave | a `MovePerson` action: the source's `ActionForceMoveToObject`, Trinculo off the shore, the sailor behind him. Needs 2 (the text follows) and 3 (a line does it) | plan |
| 5 | Things move, and a use changes the world | taking the key, opening the chest with it; `GrantItem` / `RemoveItem` are already named in `ModuleSchemas.md` §2's action row, and what a provision materialises into is #125/#127 | plan |

The order matters: 2 is what makes 1 worth having (the records stop being a second copy of the
text), and 3 and 4 are what a line can *do*. 5 is the largest, because it needs an inventory and
an instance: it is the piece the schema's `provisions` was designed for.

## 4. Open decisions

| # | question | issue |
| --- | --- | --- |
| 1 | Is a flag the character's or the world's? The original's are all the character's (`GetPCSpeaker()`), which is what a save's character document holds; a chest that has been unlocked once is the island's. Do both exist, and which does a line set by default? | #127 |
| 2 | Is a person an identity or a placement? The module places a `Trinculo` on the ship and a `TRINCULO` on the kelp shore — one man in two chapters, two records, and the source's `GetObjectByTag("TRINCULO")` finds one of them. The creatures section answers the first half — a definition is an identity, an occupant a placement of it — but not this one: both of those placements name the module's own copies of two different stock blueprints, so the two Trinculos still share nothing but a display name. Whether an author would rather define one person and place him twice is open. | #125 |
| 3 | Does the document say what a thing *is* or what this one is? The wax seal is placed under a name and a description, and the module ships no blueprint for it, so the copy of that stock ring took the placement's words as its own — right while one placement names it, and wrong the moment two disagree, which is why a blueprint its placements name two ways is defined with none of them. A placement's own name and description still have no field. The creature side drew the line the other way — an occupant keeps the words its placement supplies — and the item side has not. | #125 |
| 4 | 23 of the 28 item definitions and 11 of the 17 creature definitions carry nothing but an id: the module is self-contained now, but for NWN's stock blueprints it has no words to be self-contained *with*, and a player shown one of them is shown a machine key. Hand-author names for those 34, or let the game show nothing? The creature case is the harder one, because those eleven are what fourteen standing people are. | #120, #125 |
| 5 | Do the records replace the composed text or sit beside it? 21 of 21 areas carry hand-written prose; the composed line is the fallback. | #125 |
| 6 | Does a use live on the item (`ItemSchemas.md`'s `uses[]`) or on the space's options? The key opens a chest by the chest's own rule, which is neither. | #126 |

## 5. What is not needed

- **Coordinates.** One NWN area is one square; a placement here is "in this room", not "at this
  position" (`ModuleSchemas.md` §6). Nothing in this work needs an x and a y.
- **The engine's own scripts.** `nw_c2_default*` and `x2_def_*` are NWN's creature behaviour,
  not this module's: they are read, counted and left alone.
- **Bytecode.** A module document runs no script, and nothing here reads a `.ncs`: where a
  script exists only compiled, there is nothing to convert. This module ships the source of
  every one of its scripts, which is why the vocabulary above could be read at all.
- **Entering a place.** This module has no area event to convert, and a space's text is shown
  when the player arrives — which is what "on entering" would have meant.

## 6. What holds it

- `test_scripts/module_placement_test.gd` — 32 checks over the converted module: that it reads
  and validates, that every record is the shape the schema states and a definition id is in the
  item schema's alphabet, that a person's conversation is one their space actually offers, that
  a container holds what was put in it, that the things the original left in its holders are the
  things the document holds (the key inside the sack in Sebastian's camp, the seven things in
  the chest by the jail), that the module is self-contained — **every** placement and every
  occupant names a definition its own section holds, a stock blueprint included — and that the
  words and the records agree:
  `XDG_DATA_HOME=$(mktemp -d) DRI_PRIME= godot3 --no-window --path . -s res://test_scripts/module_placement_test.gd`
- The converter's own run, which reports what it read and refuses a document the game would.
  It reports no caveat now: the file it writes holds no reference its own two sections cannot
  resolve, in items or in creatures.
  `python3 Phase2/Tools/nwn_to_module.py Phase1/P1_Ilmatar_Masterv5c_DKM_updates.mod Phase2/MVP/Game/bcirpg_game_mvp_2024_0831A/modules/Module_Demo_004_Tempestia.json --system BFRPG --check`
- `test_scripts/shipped_modules_test.gd` — the converted module still opens, every goto
  resolves, and every `ChangeLocation` names a place that exists.
- The schema's registry: `Phase2/Godot_Toolset/Documentation/module_schema.json` has a row per
  field, which a field may not enter an example file without.
