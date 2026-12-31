# Scripts and state

Design note for what a module *does* rather than says: what a space remembers between visits,
what a line of dialogue changes, and how a person or a thing comes to be somewhere else. It
lives here because none of it belongs to one file. The original's behaviour is in scripts a
module document cannot carry, the places it acts on are the document's
(`Phase2/Godot_Toolset/Documentation/ModuleSchemas.md` §4), and what has already happened is a
save's (`SaveSchema.md`). It is written to be done in pieces, each working before the next is
added.

**Status:** pieces 1–4 of five are implemented, and with them the first half of piece 5. Piece 1
is the converter writing who and what the original placed in a space
(`Phase2/Tools/nwn_to_module.py`; `spaces[].occupants` and `spaces[].provisions`, and the
definitions they name in `items.item_definitions` and `creatures.creature_definitions`). Piece 2 is
the game saying who is here in its own words: `ModuleDocument.gd` carries a space's occupants onto
its `Locale`, and `ModuleText.space_text` builds the lines about them from those records when the
space is shown — the same place that fills in the tokens a module names the character with — so the
module no longer writes the sentence twice, and a line stays true after someone has moved. What is
here is read the same way and at the same moment: a room's things are named from the same records
(`ModuleText.what_lines`), and the converter names the things and the people the source could not,
so a room says "a chest and a heap of gold" rather than a resref and a grove with a bird in it says
"A seagull is here" rather than that something is. The records now carry state of their own: piece 3
is a row that asks before it happens — for a person standing in the room, for a flag, and for a thing
the play is carrying (`requires`, on a space's choices and its actions, on a conversation entry's
replies, and on a use) — and a space that sets one (`SetFlag`), and piece 4 is a person moved, out of
the module or into another space (`MovePerson`), which is the source's `EscapeArea` and
`ActionForceMoveToObject` read as far as a document can carry them. Both are the play-through's
rather than the module's: they ride in a save beside `place`, and opening one replays them onto the
document, which is initial state (§4 q1, answered there, and `SaveSchema.md`). A thing that moves
is done (§9): a provision becomes an instance when a game begins, and a thing can be taken out of a
room or a chest, carried, put down, worn and used, with what is carried kept as the character
document's `inventory`. A use now reaches past the character too, as far as a lock: a use may ask
what the play carries before it happens (§11), which is the key opening the chest it fits, and a room
whose own words hand the play a thing makes the chain reachable where the source never wired it
(`GiveThing`, §11). What is left of piece 5 is the other direction — `RemoveItem`, and a use whose
effect lands on the world rather than on the character — which is plan, and §4's open decisions are
the shapes it needs. The engine's four other
ways to reach a thing are carried beside them — looking at one, §5, and the verbs the original
itself offered on it, use,
open and bash — though only looking at one has the module's own words behind it: the rest are the
toolset's own boxes, and what they do is #128. The one box in this module whose script had nothing
to say but a line about the thing itself is the tracks', and the converter read it as exactly that —
the definition's own words, offered as looking at the tracks, and no verb carried for them (§2).

Beside the pieces are four moments of the source that were neither a line of dialogue nor a way on
(§8): a fight a player can lose, a blow taken in the middle of a conversation, a death, and a piece
of business two people performed while the player watched — a script, a faction or an encounter,
none of which a document carried. None of them needed a new kind of record. A person's definition
now says what they are worth in a fight and where they give up, which is the one place a document
can hold the source's factions and its hit points; two actions beside `SetFlag` and `MovePerson`
spend the play-through's own hit points and take a person out of the module by dying; and a space
between a reply and where it leads carries the line for what a player watched. Which of the people
the module placed the player is meant to fight is not a list anybody wrote — it is read out of the
module's own faction table.

The rule behind all of it is fidelity: where the Phase 1 module did something, Phase 2 does that
thing, and a difference is only ever somewhere Phase 2 cannot yet reach it — a wordless use has to
be answered with something (§5), and a conversion cannot read a script the module never shipped.
What is added rather than recovered is therefore labelled as the tool's, in the run that writes it
and in the tables it comes from, and never put in the source's mouth.

Related:

- `Documentation/SaveSchema.md` — what a play-through has become: instances, placement, history
- `Documentation/CharacterSchema.md` — the character, and the kit a character starts with
- `Phase2/Godot_Toolset/Documentation/ModuleSchemas.md` — the module document; §3 is the two
  definitions sections, §4 the placement fields this note writes into
- `Phase2/Godot_Toolset/Documentation/ItemSchemas.md` — the definitions a placement names
- `Phase2/Tools/nwn_to_module.py` — the converter, and the run that reports what it read
- `gamePlay/ModuleDocument.gd` — the reader, which carries the records onto a `Locale`;
  `gamePlay/ModuleText.gd` — the words built from them, and the tokens a module names a
  character with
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

Three things about the source are worth stating plainly, because they shape everything below.

**No script in Tempest fires on entering a place.** All 21 area files carry no event at all:
every `On*` field is empty. What the author wrote hangs on a creature, on a thing, or on a line
of a conversation — never on a square, and (except Sebastian's `p1d10seb_onheart` and
`p1d10seb_onspawn`) never on a blueprint either: every other creature carries the engine's own
defaults, `nw_c2_default*` and `x2_def_*`, which are NWN's behaviour rather than this module's.

**What does fire on entering a place is an encounter, and the module places five.** An encounter
is a toolset object rather than a script: it holds a polygon (`Geometry`, in coordinates relative
to its own position) and five event fields of its own, all empty here, and NWN's engine spawns the
creatures inside it when a player walks in. Every arrival the module actually performs is one of
these, which is why no area needed an `OnEntered`:

| where | the encounter's own template | what actually spawns |
| --- | --- | --- |
| Sebastian's camp | `p1d10sebastianbl` | `guard001`, one, `SingleSpawn` — Sebastian |
| Sebastian's camp | `nw_aniambwild` | badgers and boars, up to eight |
| Sebastian's west | `nw_trolls` | trolls, six, three kinds |
| Sebastian's south | `nw_elementalhigh` | "Elemental, High Group", level variants |
| The long grass | `nw_verminbeet` | `p1h5crab`, CR 2.0 — the crab, up to two |

(The areas are `area001` twice, then `d9sebastianwest`, `e10sebastiansout`, `p1h5area`.)

The last one is the shape to remember: `SpawnOption` 1 (single-shot — it fires once),
`PlayerOnly` 1, `Reset` 0 and `Respawns` 0 (it never fires again). Nothing stands on that stretch
of shore when the game begins; the first player to cross it brings a crab, and killing the crab
brings nothing back. The other four are the same mechanism over the engine's own stock templates,
sized to the party by `DifficultyIndex` into NWN's `encdifficulty.2da`, which is data this module
does not carry.

One of the five has since been met in the original: the southern woods' encounter fired for ccady on
2026-12-25, and the elemental it spawned killed the player outright — a water one, the group's list
being the four elements at three sizes, with `RecCreatures` 1 drawing a single creature from it. So
these arrivals are not all scenery. An encounter can end a playthrough, and no room in the recreation
can: the game has one fight of its own, and that one is a space a module action opens rather than
something that comes at the player.

The source's one other way of putting someone somewhere is a script that creates them, and the
module ships exactly one: `p1d10_trigger`, whose own header says "OnEnter: this should spawn the
Sebastian NPC at waypoint. He will then progress to player, and when close, commence dialogue."
It is a copy of the Lexicon's `CreateObject` example — the comments still call its target a
chicken — and it creates a creature from the resref `p1D10SebastianBlueprint`, which is the *tag
of the encounter above* rather than a creature blueprint, and names a waypoint (`CHICKEN_POINT`)
that no other resource mentions. Nothing in the module runs it: no area, trigger, door, creature
or conversation names `p1d10_trigger`. So it is a script the author wrote and never wired up, and
it is why this module's arrivals are the encounters' and not a script's.

No encounter can be read by a module document yet, so the crab is one of the five creature
definitions no placement names (with the mirror and the three doubles of Trinculo, Stephano and
Sebastian); the run's single guess in that direction — Sebastian, "put where their blueprint's
square says" — is a reading of his conversation's map square, and it happens to land in the area
whose encounter above fires him.

**State here is "what has happened to me".** Every flag the author set is on `GetPCSpeaker()` —
`WeMet`, `nFirstSpokenWith`, `iTalkedToSebastian`, `SR_Init` — and not one is on a place or on
the world. The one piece of world state is a thing's: whether a chest is locked, which the
chest's own script decides from what the player carries.

## 2. The document says what is here

Piece 1 is the converter writing the source's placement into the module document, so that the
later pieces have something to act on. A space now carries two records beside its text:

```json
{ "id": "The_Great_Hall_hub", "actions": [ { "action": "ShowText", "action_params": [] } ],
  "text": "You are in the Great Hall.\nIn the castle at night: …\nWays on: Prospero's abode and the castle grounds.",
  "options": [ { "label": "Talk to King", "goto": "The_Great_Hall__fixed_alanso_e04",
                 "requires": { "occupant": "KingAlanso" } },
               { "label": "Talk to Katana", "goto": "The_Great_Hall__fixed_katana_e02",
                 "requires": { "occupant": "plotMirror" } },
               { "label": "Go east to the castle grounds", "goto": "The_castle_grounds_hub" } ],
  "provisions": [ { "id": "jailchest",
                    "contents": [ { "id": "nw_it_mpotion021" },
                                  { "id": "nw_it_mbracer007" } ] } ],
  "occupants": [ { "id": "KingAlanso", "creature": "nw_noblmale", "name": "King",
                   "conversation": "fixed_alanso" },
                 { "id": "plotMirror", "creature": "nw_comfemale", "name": "Katana",
                   "appearance": "a black panther", "conversation": "fixed_katana" } ] }
```

What a player reads for that space is the text above with `Here: King and Katana, a black panther.`
and `You can see:
a chest, a barrel, a chest, a heap of gold, a chest and some jars.` inserted where the module's own
words used to say them — the people first, then the things, before the line about the ways on — which
is what `ModuleText.space_text` builds from the two records. The text itself no longer says who or
what is here.

The rules, and where each comes from:

- **A thing placed in a space is a provision**, and its shape is the one `ModuleSchemas.md` §4
  already states: `{id, quantity?, contents?}`, held by the space it is in. A container's
  contents nest: what is in the chest is inside the chest, not listed beside it. A container
  also says how much it holds — `aspects.container.slots`, the items schema's field
  (`ItemSchemas.md`) — and that is the record's one part the source has no word for: NWN says
  only that a placeable *is* a container (`HasInventory`), never how much one holds. It is read
  off the module the way the toolset reads it when it writes a document — the most things any
  one placement of the thing holds, or 1 where nothing is placed in it — so that a run of the
  converter, which writes the whole file, does not drop the counts the toolset had filled in.
  A person carries things the same way (`occupants[].provisions`), which is the same relation
  the character schema gives a character's starting kit: a holder, and what is held.
- **Who is here is its own list**, because a person is a placement and not a definition:
  `occupants` says where someone stands, and what they *are* is in `creatures` beside `items`.
  An occupant is `{id, creature, name?, appearance?, conversation?, hidden?, provisions?}` — the tag
  the module placed them under, the blueprint they were placed from, what a player is shown, what
  they look like, the dialogue they carry, whether the room says they are here, and what they hold.
- **A person may stand somewhere and not be named there.** `hidden` is a fact about the room's words
  and not about who is present: a room does not name a hidden person in either of its lines about the
  people in it — not the "Here: …" line and not the "… is here, and has nothing to say." line — and
  everything else about them stands, so their talk is still offered and a condition asking for them by
  `occupant` still holds. It is `ariel_e9stealth` that put it there: ARIEL_E9's spawn script applies a
  permanent `EffectInvisibility(INVISIBILITY_TYPE_NORMAL)`. The engine draws that as a ghost rather
  than as nothing — a player of the original found a figure standing among the trees, translucent and
  plainly on screen, so the effect is a shader and not an absence (2026-12-25) — but what the scene
  says about her is the author's own words, and they lose the figure rather than show it: "Between two
  trees up ahead, you swear you can make out the figure of a person", and then, coming closer, "what
  you saw disappears into the darkness of the forest. You start to think you were mistaken"
  (`figure1`'s first two entries). A room's words cannot draw a shimmer, so this one draws nothing at
  all — the half of it the author wrote himself — and the source's own `ariel_e9` makes her speak
  first: the woods gains the same guarded `StartConversation` the camp has for Sebastian, so a player
  is addressed before there is anything to see.
- **A person may be shown as what they are, as well as named.** `appearance` is one line about what the
  source says this one looks like, written where that is more than a name, and the room's own line reads
  it: `Here: King and Katana, a black panther.` — the name, a comma, then the line. It is `plotMirror`
  that put it there. The author placed her from `nw_comfemale`, the stock commoner, and set the
  placement's own `Appearance_Type` to 202, so the figure a player sees standing in the great hall is a
  black panther while the tag she answers to is `plotMirror` — and her talk calls the player "Two Legs"
  ("What do you seek from me, Two Legs?"), a line that only makes sense from something on four of them. A
  room that named her Katana and nothing more would have a player meet a woman. The words are the
  converter's own and not the source's: the source keeps an appearance in one number, a row of
  `appearance.2da`, whose model is not in the module and whose text is a line in NWN's shared table, so
  `APPEARANCES` (`nwn_to_module.py`) is where the tool says what a row is — and it holds one row, because
  a row belongs there only where the room's name does not already say it: the scrub's dog and the mushroom
  grove's seagull are 176 and 292 and are left out, a line reading "Dog, a dog" being the tool talking to
  hear itself. Nothing is reported for a row the table does not hold, a table of what the tool has to say
  being no reading of the source that could fail. `ModuleSchemas.md` §4 states the field, the toolset's
  place form edits it, and a document is refused in its own words when the line is there and is not a
  non-empty string (`ModuleDocument._validate_occupant`).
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
  for a script to look up and never put in a room — the eight containers it places, the three things
  it places as scenery, and its six
  creature blueprints, five of which no placement in the source names. Then everything else
  anything references: 14 stock item blueprints, named by 16 of the 35 placement records, and 11
  stock creature blueprints, named by **every one of the fourteen creatures an area places
  here** — the author renamed stock appearances rather than authoring creatures. A module may not
  name a definition it does not hold, so each of those 25 is copied into it under the source's
  own resref, the only handle such a blueprint has. Where the source says nothing about the
  blueprint — 13 of the 14 items and all 11 creatures — the copy carries what it is called from
  the converter's own table, which now names every one of them, rather than coining words out of
  NWN's palette.
- **A name is written only where the module gives one** — a placement's `LocalizedName`, a
  placeable's `LocName`, a blueprint's first name, and only where it is not the tag read back.
  Five of the 31 item definitions are named by the source (Sebastian's Rage, Sebastian's Key, Odd
  Journal, Sebastian's Items, and the Wax Seal, which the source names on the placement of a stock
  ring) and 26 are not; all six of the module's own creature definitions are, because a `.utc`
  carries a first name and the author filled it in, and none of the eleven stock ones is. The run
  says which, either way.
- **A description is written from the same three places, and is the definition's.** The author
  described six things, and **all six are in the document**: the two items he put in containers (the
  key, the wax seal) and the two containers themselves (the sack, the bag) — those four only since a
  placeable's `Description` was read: it was carried by nothing before, so nothing a room offered
  could show it, and the screen those words open is §5 — and two the format had no place for at all,
  the stone door standing in the scrub and the fruit tree in Caliban's ground. Those two are there
  under a rule of their own: **a thing the author made something of is a thing the space holds** —
  wrote words about it, or ticked a box that gives it a verb, which is the same act of making one
  thing out of another — whether or not it holds anything itself, because a room can only offer what
  it has a record of
  (§5, and `ModuleSchemas.md` §4's own words: a provision is the initial placement of instances of a
  definition). So the scrub records a stone door and Caliban's ground records a tree, the game lists
  each as prose where it stands and offers to look at it, and the door goes on being a way on beside
  that. Both are defined by the source's own resref — it ships no blueprint for either — so the
  words an author wrote on one placement are the kind's: the tree is one of seven of its resref in
  three areas, and the run says so rather than leaving it to be discovered. A third thing joins them
  by the same rule and a different box — the scrub's orange tree, whose one sentence the author wrote
  in its `Conversation` field rather than in a description, which §5 follows.
- **A thing's other verbs are the toolset's own boxes, and carry no words.** The four ways a player
  can reach a placeable are the manual's (§6: use, open, bash, examine), and three of them are a box
  the author ticked rather than prose he wrote: `Useable` gives `use` — and is what the manual gates
  `examine` on — `HasInventory` gives `open`, and a thing that is not a `Plot` can be bashed. The
  converter reads those boxes the way it reads a `Description`, and for the same reason: a ticked box
  says the author made something of this thing, so it is a thing the space holds. What the box gives
  is carried as the definition's own `uses`, each stated with a verb and, usually, no message at
  all (`nwn_to_module.py`: `_toolset_boxes`, `_verbs_the_source_offers`). Eleven definitions here
  carry a box — every container the source places, opened and bashed; the stone door, opened and
  bashed; the fruit tree, bashed, being neither a container nor a plot; and the tracks, being a
  plot with `Useable` ticked and nothing else — and ten of them are carried as the definition's own
  `uses`, each stated with a verb and no message at all. A box ticked on one placement is a verb on
  the kind, the same rule the descriptions follow, and the placements disagreeing about which verbs
  they give is reported rather than guessed at — nothing, today. What a use *says* is a script's,
  and the toolset's `OnUsed` for the tracks names `x1_tracks_used`, which the module does not ship
  and a document cannot read (§6); so the converter keeps a second table, `WORDS`, keyed the way
  `NAMES` is and then by verb, for the uses whose intent the scene makes plain enough to put in the
  module's voice. One line is in it — the tracks' — and the run lists every word of the tool's own
  that reached the document, because those words are the converter's and not the source's. It says only what the module has: a dog's
  tracks, a rope dragged beside them, and the two rooms the tracks stand in. The dog is the
  module's own creature, placed in The scrub with its conversation (§6), so nothing there is a
  plot the author did not write.

  The tracks' box is also the one the converter read rather than carried. What that script would
  say is about the tracks themselves, and a thing's own words are its description rather than a
  verb's — so `WORDS`' line for them is written as the definition's `description`, which is what a
  room offers a player who looks at the thing (§5), and the `use` is not carried at all
  (`nwn_to_module.py`: `READ_AS_WORDS`). Carrying both would offer the tracks twice, once of them
  with nothing to say, a use being offered by what it is and not by what it says. So the module's
  one `Useable` box becomes the one thing a room offers to look at with no verb beside it, and the
  run names the box it left behind, the way it names the words it wrote.
- **What the source could not name, the converter names from a table of its own.** A stock
  blueprint's name is a StrRef into NWN's `dialog.tlk`, and a placeable is often placed under a
  tag and nothing else, so those 26 are unnamed because the words are not in the module rather
  than because anybody left them out. `Phase2/Tools/nwn_to_module.py` holds a `NAMES` table keyed
  by definition id — a placed thing by its tag, a blueprint by its resref — and writes a name into
  every definition that has none of its own, so a name the source *does* carry is never overruled.
  It lives there rather than in the module so that a re-run of the conversion writes the same
  document: names typed into a converted module are lost the next time its `.mod` is. Mostly it
  names by what the source's own handle says and no more — the resrefs say a gem is a gem, not
  which gem, and NWN's data files are not on this machine to ask — so a barrel is "a barrel", each
  of the three chests is "a chest", and a potion is "a potion". Where the handle says nothing at
  all, the module's own records have to answer: `it_crewps025` is placed by no area, but the
  module's crab blueprint equips it (`EquippedRes`, the list a creature's own natural attack is
  worn in), so it is named for what it is worn as, "a creature's weapon". All 26 carry a name now,
  and no definition reaches a space as a machine key. The eleven
  stock creatures are the same job one section over, and the same table takes them, but a person's
  word is the placement's: the author typed `Trinculo`, `King`, `Sailor` and `Dog` over eleven of
  these appearances and left one area naming nobody, so a creature's definition is only ever read
  for that one — the seagull in the mushroom grove, "a seagull". All eleven are named that way, by
  what the resref says the kind is ("a beggar", "a commoner", "a dog", "a guard", "a sailor", "a
  nobleman", "a seagull", "a shopkeeper"), and the two `nw_gyp*` resrefs — the appearances whose
  source word is a slur — take the neutral word for the same kind of stock figure, "a traveller".
  They are types, not the two people the module casts with them: those are named by the areas they
  stand in (Trinculo on the ship and the kelp shore, Ariel in the woods), and a definition named
  after one placement's character would call the next stranger holding that appearance by their
  name — which is exactly the confusion §4 q2 is about. The run reports both counts, and any
  definition it could not name at all, which is the table asking for a word.
- **A kind is a common noun, so a line that opens with one is a sentence.** Naming a stock
  creature rather than a person gives the game a name in lower case — "a seagull" — and the line
  the composer writes for silent company starts with the name, so it would read "a seagull is
  here". `ModuleText._sentence` gives that one line its capital, and leaves a person's own name
  exactly as it stands ("King Alonso is here, and has nothing to say."). Nothing else about the
  composed text changes: what a space says around those lines is still the module's own words,
  character for character.
- **The blueprint's words go on the definition and the placement's on the placement.** An
  occupant carries `name` and `conversation` where the area supplies them — the author typed
  `Trinculo` over a stock appearance, or gave the placement its own dialogue — and the one
  person the converter puts in an area by his blueprint carries neither, because the blueprint is
  the only word on him and the definition already holds both. This is the answer §7 q6 of
  `ModuleSchemas.md` asks for on the item side.
- **The source's own numbers on a placed thing** — stack size and charges — are not carried:
  the document declares one game system, and the items subschema's units are undefined (#122).
  Its cost is, on a kind a player may pick up, as `economy.cost`; and its weight, as
  `economy.weight`, out of `baseitems.2da`'s `TenthLBS` by its base item, since the source
  states no weight on a thing at all. Both are the source's own numbers, carried as they stand.
- **The words about the people are not written into the text.** Piece 1 records who is here and
  piece 2 says it, so the hub's `text` carries the scene and the ways on and nothing about the
  people standing there: `ModuleText.space_text` puts the line before the `Ways on:` line, which
  is where the converter used to compose it. Written once, and true afterwards — move Trinculo
  off the shore (piece 4) and the shore stops naming him, with no text to keep in step. A space
  **states `occupants` whether or not anyone is standing in it**, which is a fact about the record
  rather than about the words: an empty list and an absent one both leave a space holding nobody,
  and a space holding nobody says nothing about anybody — the composer builds no line for one, and
  the line it used to build, "Nobody is here.", was dropped, its whole force being that somebody was
  expected (`ModuleText.here_lines`). What the two shapes differ in is the record itself, which is
  what a condition reads (`Game._occupant_record`); the tests check that rather than assuming either.
- **What is here is built the same way, from the same records, for the same reason.** The hub's
  `provisions` are the things in it and its definitions are what they are called, so the line is
  built when the space is shown: one line, after the people, since a person is not a thing. A
  space states `provisions` only when it holds something — an absent list and an empty one both
  leave the prose alone, which is every space of a hand-written module — and a thing the module
  cannot name for is shown by the id of the definition it was placed from rather than left out, so
  a room is never bare of something a player could be shown. What a container holds is not read
  out with it: the chest is in the room, and its contents are the chest's business until the chest
  is opened, which is a screen of its own (§5, #126).
- **What the play-through has done is the document's to ask about and to change, and it is not what
  is here.** Two shapes carry §1's scripts. An option may **ask** before it is offered — `requires`,
  a person standing in this space and a flag holding a number (one question, `flag` with `is`, or
  several at once, `flags`, where every test must hold), each optional, a flag nothing has set
  reading as 0 the way the original's `GetLocalInt` answers for one — and a space may **change** the
  play-through with one of four actions beside the seven the game already dispatches, each standing
  where `ShowText` would so that the space says its own words and the change is read off the screen
  they are on: `SetFlag` names a flag and the number to give it; `MovePerson` names a person and then
  either nothing — they are out of the module, which is what an `EscapeArea` comes to, a run to a
  waypoint nobody can see, and what Caliban's and Stephano's come to — or the region,
  location and space they now stand in, which is `ActionForceMoveToObject` as far as a document can
  carry it without coordinates (§6); `KillPerson` names a person and takes them out of the module by
  dying, which is that same departure with the record saying which of the two it was — the dog's kill
  ending (§8); and `DamagePlayer` names a number of hit points and
  spends them from the play-through, which is what the original's `EffectDamage` on the speaker comes
  to where the module's own words already say the player was hurt (§8). What a
  condition asks after and what a move moves are the same handle: the tag the module placed a person
  under, which is what the original's own scripts look a person up by. The converter writes a
  condition of that kind on every option that starts a conversation with somebody the module places,
  which is what the example above shows, and asks after a flag, moves a person, kills one or takes
  hit points off the player only where it
  could read the script that made it — a script the conversation names, or, for Caliban, ones the
  module ships for him that nothing carries (§3). What it will not do is read a fight into a module
  nobody offered one in: the person a fight is about and the numbers they are worth are written where
  the module's own faction table says so (§8).
- **What is not written**: scenery — a fruit tree, a bed — which the text still reads from the
  props as it always has; and a thing that carries a conversation, which is already an option where
  a script on the thing starts it and which the run reports where none does (below, and §3) — with
  one exception, a box whose whole content is one line, which holds no talk and is read as the
  thing's own words (below). A record is for what a later piece will act on. The worked example is
  the one in Caliban's ground (`p1_f6caliban`): the hand-written sentence calls it "a dragon's
  skull picked clean", and the module really does place one there — `x0_dragonskull`, tag
  `DragonSkull`, the only dragon's skull in the module — but nothing is inside it and no event
  reaches it, so it exists for a player as those words and nothing else (§6).

**A thing's Conversation field is not a thing a player can do — but a box holding one line is the
author writing about the thing, and that is its description.** The field is read on a placeable and
on a door the same way it is on a creature, and it is a *placeable* this module uses it on: the
scrub's `x3_plc_treel017` — a stock tree, not the `x3_plc_treem017` whose branches the author wrote
about — carries `p1_f7_fruit_tree`, the one line "There is fruit growing on the tree... Are those
oranges?". The field on its own is only the `.dlg` an `ActionStartConversation` plays: it does not
play itself, and this instance's every event slot is empty — no `OnUsed` to run the toolset's stock
`nw_g0_convplac`, no `Useable` box to put a use on the radial at all, and no script anywhere in the
module naming the tree or its conversation. So the original gave a player no way to hear that line.
What the recreation does with it is read the box for what it holds: **one line**, no replies, no
script on the line and no end script behind it, and nothing in the module starting it — which is not
a talk at all but a sentence the author wrote about the thing, in the one box he had to hand. A
thing's own words are its description (the reading `READ_AS_WORDS` makes of a use's words, one box
over), so the line becomes the tree's `description`, the tree becomes a thing the space holds by
that rule (§2's), the scrub offers looking at it, and the conversation is not written out at all —
there is no talk in it to keep. The reading follows **the placement** and not the resref: the module
places this tree five times over four areas, and the box is on the one in the scrub, so the author's
one sentence stands in one room rather than on every orange tree a space holds, which is what a
definition describes — a kind, where the box describes a placement. The run names the reading as the
tool's (`SPOKEN_AS_WORDS`, `_the_words_a_thing_speaks`), and refuses it — leaving the box alone and
saying so — where the conversation turns out to be a talk after all, or where the placement states a
description of its own that the box would have replaced.

**That distinction is still drawn, one object over.** The door out of Sebastian's camp carries a
conversation whose box holds a talk — replies, and a script that asks before it sends a player
through — so nothing about it changes: it is reported as carried by something that never speaks it
and kept with the conversations nothing starts. That is the point of reading the line rather than
offering it: *carried by nothing* and *carried by something that never speaks it* remain two reasons
for the same bucket, and the bucket's own text says so rather than blaming the creatures; a box whose
whole content is one sentence is neither, because it never held a conversation to begin with. So a
conversation set on a thing is not mistaken for a conversation no one carries, and a sentence set on
one is not mistaken for a talk.

As the run reports it: the people standing in spaces, the things placed — how many lie inside the
containers, how many containers are left empty, and what a creature carries — and the definitions
that answer for them, item and creature, each split into the blueprints the module ships, the ones
it places and the stock ones it defines its own copy of. Nothing dangles: every placement and every
occupant names a definition its own section holds, and the run reports no caveat. The counts are
the run's to print and `test_scripts/module_placement_test.gd`'s to check against the shipped
module, which is where to read them; they are not repeated here, because a count copied into prose
goes stale the next time the converter learns something, and the ones that used to stand in this
paragraph did. From those records the game now says the words the converter
used to write into the text — the people for every space of the converted module, character
for character, against the document as it stood before this was done — so what a player reads has
not changed, and there is one place left to change it. The names are the one deliberate
difference: a room used to be told what it held under the ids of the things in it, and a place
whose only company an area never named used to be told that something was there — the room now
says "a chest and a heap of gold" and the grove "A seagull is here, and has nothing to say.",
which is what the `NAMES` table is for.

**The run says what it could not read, and where the tool read instead.** A conversion is only as
honest as its silences, so the report has a line for each. A **link guard** the table has no reading
for — `Active` on a conversation link, now read on every link and not only on the starting list —
leaves its option **unguarded** and is named in `guards_not_read`, "openings whose state this tool
cannot read or write, left opening where the original lists them first", because an option that cannot
ask is better than a player line that has gone missing; the author's `calibanf6pathing` is the one, a
script that does not compile. A **lock** is written from the placement's own fields (`Locked`,
`KeyName`) rather than from a script, and every one it guards is named in `locks_from_the_source`,
with the two it could not write kept apart: `locks_without_a_key` (a key the module does not ship) and
`locks_two_ways` (two placements of one thing locked differently). A **line a person says as a player
arrives** is `lines_said_on_arrival`. And every **creature script** the table has no reading for, that
is not one of NWN's own handlers, is named in `creature_scripts_not_read` — which is what makes the
next one visible instead of silent.

**A direction is read from the author's own map, not from the wall the way out stands against.**
Nineteen of the twenty-two areas carry their square in the name the module files them under or in the
`Name` field the author typed on them — the beach is `F8_homebase`, the hay field `p1I4area` — and a
step between two of them says where the next place lies on the island, which is what a player is
being told; a doorway in a room's south wall says nothing about where the place behind the door is.

**Which way round his squares read is decided by his own names, and by nothing else in the module.**
Three areas carry a compass word in their name — `d9SebastianWest`, `e10SebastianSouth`,
`g5BoatNorth` — and read as letters west to east and numbers counting south, all three are true of
the places they sit beside: D9 lies west of the woods E9 and E10 south of it, G5 north of the ship
G9. Read the other way round, not one of the three is. Nothing else in the module names a direction:
a sweep of all 212 resources in the source finds a compass word in seven of them — those three, the
module file that lists their resrefs, and three scripts in which `east` only ever falls inside
`least` or `BEAST` — and NWN itself has no world map to appeal to, each area being a room of its own
with an origin in its own south-west tile.

**His rooms, though, are laid out a quarter turn from that, and the run measures it rather than
hiding it.** Three counts against the module itself back the other reading, each over the steps it
can be made over: the edge he put each way out on fits the reading his rooms are laid out by 29 of
39 where it fits the one his names describe 5, the spot the step puts a player down on 30 of 36
where his names fit 2, and of the 27 steps the module agrees with itself about — the way out's edge
and the landing spot naming opposite sides of the two rooms — 25 fit his rooms and none fit his
names (`MAP_SQUARE`). So on the walk a player is offered, read the author's way, the hay field
`p1I4area` stands three squares east and four north of the beach where the module opens
(`F8_homebase`) — north-east — and the author's own door and trigger placement puts it south-west.
His words are what is followed: what a player is asking is where the next place lies, and the option
says that. So the option's compass word is read from the two places' squares as his names read them,
and the author's own way out answers only where the map cannot — a room off it at either end, which
is the castle grounds, the Great Hall and the recreation's own room.

**Where the two disagree, the map wins, and the run says so.** The way out of a room also states a
direction of its own: **39** of the run's 43 ways out — a door or trigger leading to another room,
counted once per pair of rooms — stand within one tile of an edge of the room left behind, so each
could be read from its wall instead, and on **33** of them the two readings disagree
(`exits_the_edge_calls_otherwise` names every one, with the edge it leaves by beside what the squares
say). The map is what the option says. NWN's map being a normal map — the area editor opens facing
north, its origin the south-west tile — is what makes an edge readable as a direction at all; it is
simply not the thing a player is asking about. The four ways out that stand near no edge are the
castle grounds' door into the Great Hall and three paths left out in the open, the ship's, the kelp
shore's and Stephano's camp's, all three of them onto the beach
(`exits_with_a_way_out_on_an_edge`). Three of those four still get a direction, the map answering for
them where no wall can; the fourth is a doorway rather than a path onto the beach, standing sixteen
metres into its room, on no edge and joining no square at the other end, so it is the one step
offered with no direction at all (`exits_without_a_direction`).

**Where the two ends of one way disagree with each other, that is the author's placement and not
this tool's reading.** `ways_that_do_not_line_up` names the ten ways of the run's 43 it happens on —
"the way out of one room not leading to the edge facing it in the next" — and neither end is
corrected for the other: the direction offered is the one the author's own map gives the step, and
the ground the player is put down on is where he put it. The same placement is what the map of the
island draws (§4 q12), where the same counts come out one higher — 43 ways out of 47 on an edge, 34
and 11 — because that page counts the source's own doors and triggers one by one rather than one per
pair of rooms.

**Where the reading is the tool's, it says so.** `given_by_the_words` names a `GiveThing` the author's
prose asks for and no script performs; `conversations_placed_by_the_words` names a conversation the
module's own words put somewhere no resource carries it, and `placed_by_the_words_nowhere` the ones
whose area the module does not hold. Those tables (`GIVEN_BY_THE_WORDS`,
`CONVERSATIONS_THE_WORDS_PLACE`), a lock's becoming a condition on the verb that opens it, and a
box holding one line becoming the thing's description (`SPOKEN_AS_WORDS`), are the
tool's reading and are reported apart from anything the engine asked for — and the module's own
`_notes` name all four, so the file says it about itself to a reader who has only the file
(`build_module`'s `notes_of_the_tool`). That is the rule
the whole note keeps: what is added rather than recovered is labelled as the tool's, in the run that
writes it and in the tables it comes from, and never put in the source's mouth.

## 3. The five pieces

| # | piece | what it changes | status |
| --- | --- | --- | --- |
| 1 | What is here | the module document: who and what the original placed (§2) | implemented |
| 2 | The words come from the records | `ModuleDocument.gd` carries occupants onto the `Locale`, and `ModuleText.space_text` builds the hub's "Here: …" and the line about people with nothing to say from what the space holds — on every screen that shows a space, through `Game.space_text` — so the module stops writing the sentence and a name stays true after someone has moved. The prose a module writes for a place is what the place looks like and not who is in it, and the converter's hand-written area text keeps to it: the scrub's description used to name the animal caught in it, so the words were still there after the dog had gone — what it says now is the tracks crossing it, and the animal is left to the records that place it (`nwn_to_module.py`'s `nwn_area_text.json` notes). The composer builds no line at all for a space that holds nobody: "Nobody is here." was written for an empty list and has been dropped, since it presumes a player who expected somebody — a room that never held anyone was telling them nothing, and a room somebody has just left has already said so, in the words that sent them off and in the options that went with them. The empty list is still a record, and the converter still writes one for an area that recorded nobody; what it is no longer is a sentence | implemented |
| 3 | A line changes something, and an option can require it | a row gains a condition — a flag set, a thing carried, a person standing here — and a space gains a `SetFlag` action beside the seven the game already dispatches; the flags themselves are the save's (or the character's: §4 q1) | implemented for a flag, a person standing here and a thing carried, on a choice, on an action and on a use |
| 4 | People move, and leave | a `MovePerson` action: the source's `ActionForceMoveToObject`, Trinculo off the shore, the sailor behind him. Needs 2 (the text follows) and 3 (a line does it) | implemented, in both forms: out of the module, and into a named space |
| 5 | Things move, and a use changes the world | taking the key, opening the chest with it; `GrantItem` / `RemoveItem` are already named in `ModuleSchemas.md` §2's action row, and what a provision materialises into is #125/#127 | reading implemented; taking, carrying and using implemented (§9); a use may ask what the play carries (§11) and `GiveThing` hands it a thing; `RemoveItem` is plan |

The order matters: 2 is what made 1 worth having (the records stopped being a second copy of
the text), and 3 and 4 are what a line can *do*. 5 is the largest, because it needs an inventory
and an instance: it is the piece the schema's `provisions` was designed for. Its reading half
came with 2, since "what is here" and "who is here" are the same kind of record read the same
way, and the half where a thing leaves the room and becomes what it is when it does is §9 — what is
left of 5 is a use whose effect reaches the world rather than the character, and taking a thing away
again. A use asking a condition is not that: it is the same condition every other row asks, read by
the same reader, so the key a lock wants is asked for where the lock is and not in a second
vocabulary (§11).

**How 3 and 4 were read.** The document runs no script, so what a script did has to be read at
conversion time and written as a fact — and where the reading cannot be made, the run says so
rather than guessing at it. The converter holds one table of the scripts whose meaning it knows
(`nwn_to_module.py`, `CONVERSATION_SCRIPTS`), keyed by the name a conversation's own event gives:
`meetdog` sets `WeMet` to 1, `metdog` opens a line only while that flag is set, `rundoggy` takes
the injured animal out of the module, and `p1f4steph_exit` takes Stephano out of it when the player
offers to walk him back to the ship. Three more names are Sebastian's and are read below; six are
§8's — a death (`deaddog_f7`), a wound (`p1d10seb_hit`), and the four scripts the kelp shore's
conversation runs between its words, which staged something a player watched and a document can
only say — and three of which are read as a `MovePerson` as well, because the waypoint all three
name is the crossing out of the room (§6). Seven more are the second meetings Alonso's, the katana's
and Trinculo's conversations open on: the guards `alanso1`, `sc_katana_add01`, `sc_001` and
`p1i3s_trnc2`, and the lines that set
what they ask (`alanso2`, `at_katana_add01`, `p1i3s_trnc1`), all read below. Those twenty are the
whole of what 26 scripts hanging on a conversation's events add to the document — four flags and
**three departures**, a death, a wound and four lines, from the twenty the table knows and not from
the six it does not. Two of the departures
are the conversation's own scripts, and they sit in two different places in it: `rundoggy` is the
DLG's EndConversation, which the engine runs when the dialogue closes however it closes, so every
ending the conversation has carries `MovePerson` of the dog — except where a death answers the same
space instead (§8); `p1f4steph_exit` is on one *line* of
Stephano's — the player's offer, on three lines of the conversation — which the engine runs as that
reply is taken, so the space the reply leads on to is the entry that answers it and there the
`MovePerson` stands (`takes`, `CONVERSATION_SCRIPTS`). An entry's line can say the same thing about
its own space; none does here. **6 scripts on a conversation** have no reading at all, and nothing
they did is in the document; the run lists them, and the dog's own kill script used to be one of
them, which is why the dog could be killed and nothing in the document
died — now that script is read as the death it is, and the dog's kill ending carries that rather
than the escape and nothing else (§8). **One opening** the original lists comes after one that asks
nothing at all, which the engine never reaches: `b11convokingal` opens on a way in guarded by
nothing — the line that greets a player Prospero has been waiting for — so the way in it lists
*below* that one, the greeting for a player who has not been introduced, is dead in the module as it
ships, and the document offers what the engine would rather than an option no player could be shown.
The run names the openings it dropped. That conversation is one nobody in the module carries, so the
loss is the run's to report and not a player's to feel.

**Where the guards are read, nothing is ranked.** Sebastian's conversation has three ways in — a
player the figure runs up on, a player he has already spoken to, and a player he has been taken
back to the boat by — and the original tells them apart by the order it lists them in, playing the
first whose guard passes. A document cannot say that: an option's condition is a filter, and no
rule gives one option priority over another. What it can say is the whole of each state. Every
opening's option asks for its own guard *and* for the negation of each guard the original lists
before it — `requires.flags`, the same question asked again, every test of which must hold, a
guard asking whether a flag is 1 being unsatisfied by a flag holding anything else, a flag nothing
has set reading as 0. The opening that greets a player at the start therefore asks that neither
flag is set, the second asks for `iTalkedToSebastian` and not `iGoneToBoat`, and the boat one asks
for `iGoneToBoat`: exactly one of the three passes at any moment, and which one does not depend on
the order they are written in. The first talk is what puts the play in the second state —
`p1d10seb_settalk` is on the entry he runs up on, so arriving there sets `iTalkedToSebastian`
(`sets`, `CONVERSATION_SCRIPTS`). The boat opening is written as the original guards it and stays
closed, since nothing the tool reads sets `iGoneToBoat`. Two scripts of the source's would, and
neither is read, for two different reasons. `p1d0seb_telenpc` is on the entry that answers "Yes, I
think so" — the player telling him the way back — and sets the flag as it sends him to the boat
alone; it is one of the 6 the run lists as unread, and a reading of it is the tool's to write.
`p1d0seb_teleport` is on a *reply*, the player's "we should return to the ship at once", and sets
the flag as it moves the whole party there; a reply's script is read for what it shows and who it
takes away and for nothing else (`takes`, and §3's narration), so a flag one sets is a thing the
document has no place for at all rather than a script nobody read.

Where a script's effect is real but a document
cannot carry it whole, the run says what it read and the shape changes to fit: `rundoggy`'s
`EscapeArea` sends the dog to a waypoint the module ships, a document has no coordinates (§6), so
`MovePerson` with nothing after the person's name is the reading — the dog is out of the module,
which is what a player sees when it runs.

**The third departure, which no conversation asks for.** Caliban's is not in his conversation at
all. The module ships the toolset's own "NPC leaves area after conversation" pair for him —
`calibanfruitpath` (`EscapeArea(FALSE, WP_CALIBAN_F6)`, a walk) and `calibantreef6` (the same call
running) — and attaches neither to anything: his `.dlg` names no script, no object in any area
carries either one, and the waypoint they name, `WP_CALIBAN_F6`, is in no area of the module, where
the only Caliban waypoint shipped is `WP_CALIBAN_01`, where he stands. The author wrote the ending
and never wired it. So this reading is the author's words rather than the engine's, it is keyed by
the conversation and names the person rather than by a script's name
(`nwn_to_module.py`, `LEAVING_CONVERSATIONS`), and what it comes to in the document is what the
dog's comes to: the conversation's three endings, each the only way out of itself, carrying
`MovePerson` of Caliban. The run reports it apart from the departures a conversation's own scripts
ask for, so that whoever reads the run can tell the engine's word from this tool's reading of the
module's. Nothing else here is left over from that pair: the two scripts are still reported as
unread for what they mean *as scripts* — a document has no place to run one — the reading is what
they were for.

One more thing the module means by moving somebody is the walk off the shore, and it is read as a
move. Eleven replies of the kelp shore's conversation send the sailor or Trinculo to `WP_locI3toI4v2`
(`p1i3s_s_pnch_wlk` on four of them, `p1i3s_s_wlk_away` on three, `p1i3s_t_wlk_away` on three — the
first of those also having the sailor attack Trinculo before he walks — and `p1i3s_s_punch_t` on one
more, which punches and walks nobody). That waypoint is not a place to stand: it is one of the three
at the way out toward the next stretch of shore, standing *inside* the standard area-transition
trigger `locI3toI4v2`. Measured off the module, every `WP_*to*` waypoint in it stands inside the
trigger it is named for, which is what the author's waypoints are for — and the one waypoint he means
a creature to stand on and stay at, `WP_boatTeleportNPC` (`p1d0seb_telenpc`'s jump target), stands
clear of every trigger. So walking to it is walking onto the crossing, and the engine takes whoever
crosses out of the room.

Which crossing, though, is read from the author's own words rather than from the square his waypoint
stands on. All three of the scripts that walk somebody call that waypoint `oBeachWP` — his name for
the thing, three times over — where the tag `WP_locI3toI4v2` only follows the trigger it stands
inside. Three other things in the module say the beach: the two replies that send Trinculo off are
"(Go back to the boat with Trinculo)" and "Let's return to the ship."; this module's own idea of the
boat as a place to arrive at is The beach, where `WP_boatTeleportDest` and `WP_boatTeleportNPC` both
stand and where Sebastian says "I am content back at the boat"; and the shore has an unlocked door to
it, `I3ToBeach`. So the four scripts are read twice over: as what a player watched (§8) and as a
`MovePerson` to The beach, written on the entry that says what happened. The person walked is one the
module placed, not one a script brought in, so The beach is given the talk the kelp shore had —
asking for Trinculo by name, so exactly one of the two rooms offers it and only while he is there
(Game._requires_holds) — and that is the converter's `placed_people`, collected beside the people a
script brings in.

And one of those walks takes the player with it. The reply the player takes that sends Trinculo off
says they go along, and a document has one way to say that: the narration's own way on names a space
of the module, which ends the talk and carries the play there, travelling between locations exactly
as a room's own choice does (`Game.change_node`; `ModuleSchemas.md` §3). So
`shows_p1i3s_t_wlk_away`'s `[Continue]` carries `goto: "The_beach_hub"`, and the two sailor walks,
which no reply says the player went on, carry no way on at all. Reading the choice that way is this
tool's and not the source's — the author's script moves Trinculo alone — and the run names it under
`walks_the_play_goes_with`.

That is the difference between these and a leaving: `rundoggy` and `p1f4steph_exit` take a
person out of the module, `calibanf6`'s reading moves one out, and these three name a place the
person *did* leave, one room over. The other is `p1d10seb_onheart`, which walks Sebastian toward
whichever player he can see and then starts a conversation with them: its target is a person rather
than a place, and what it does is an opening, not a move — it is a heartbeat that fires again and
again and the flags it keeps on the player to fire once are among the 6 the run cannot read.

## 4. Open decisions

| # | question | issue |
| --- | --- | --- |
| 1 | Is a flag the character's or the world's? **Answered: the play-through's, kept beside `place` in the save and not in the character document** — so a line sets the play-through's flag, and a flag is not a thing's condition (`SaveSchema.md`, `flags`). The original's flags are all on `GetPCSpeaker()` because the engine has nowhere else to put them, not because they are the character's: the character document is a sheet and an inventory, and a flag is what has happened to the play rather than what somebody is. What has happened to *a thing* — a chest unlocked once, which is the island's — is not a flag and does not come through here; it is an instance's own condition, which is q8's second half and #127. The same call covers what a fight does to a character: its hit points are the play-through's too, kept in the save's `character_state` beside these flags rather than on the sheet (`CharacterSchema.md` q10). | #127 |
| 2 | Is a person an identity or a placement? The module places a `Trinculo` on the ship and a `TRINCULO` on the kelp shore — one man in two chapters, two records, and the source's `GetObjectByTag("TRINCULO")` finds one of them. The creatures section answers the first half — a definition is an identity, an occupant a placement of it — but not this one: both of those placements name the module's own copies of two different stock blueprints, so the two Trinculos still share nothing but a display name. Whether an author would rather define one person and place him twice is open. | #125 |
| 3 | Does the document say what a thing *is* or what this one is? The wax seal is placed under a name and a description, and the module ships no blueprint for it, so the copy of that stock ring took the placement's words as its own — right while one placement names it, and wrong the moment two disagree, which is why a blueprint its placements name two ways is defined with none of them. A placement's own name and description still have no field. The creature side drew the line the other way — an occupant keeps the words its placement supplies — and the item side has not. | #125 |
| 4 | 26 of the 31 item definitions and 11 of the 17 creature definitions carry nothing but an id: the module is self-contained now, but for NWN's stock blueprints it has no words to be self-contained *with*, and a player shown one of them is shown a machine key. **Answered**: the converter names them from `NAMES` on the way in (§2), which is where an author puts words to the rest — all 26 things ("a gem", "a potion", "a creature's weapon") and all 11 people. None is left for the author's own word: the last, `nw_it_crewps031`, has no word of its own in its resref, so it is named by what the module does with it — the crab wears it. The names are the source's handle read aloud, so a thing is "a gem" and not which gem, and a person is "a traveller" and not anyone in particular. | #120, #125 |
| 5 | Do the records replace the composed text or sit beside it? 21 of 21 areas carry hand-written prose, and the composed scene is still the converter's fallback for the ones that do not. Answered for the half this work has reached: who is here is the records', and the composed text no longer says it (piece 2). Whether the scene itself stops being composed is open. | #125 |
| 6 | Does a use live on the item (`ItemSchemas.md`'s `uses[]`) or on the space's options? The key opens a chest by the chest's own rule, which is neither. | #126 |
| 7 | How does the document say a space fills after the game has begun — a person who arrives, or a thing that appears — when the source's only way of saying it is an encounter (§1)? **Answered for a person, and the answer is the source's own mechanism read in the document's vocabulary** (§11): a space states what happens as the player arrives as `actions`, an ordered list of the same `{action, action_params}` a space has always stated one of, and each element may carry the `requires` a choice already carried — so the trigger *is* the arrival, and "once" is a condition on it rather than a second mechanism. The verb that brings somebody in is `SpawnPerson`, which stands a person the module holds a blueprint for and has placed nowhere in this space; it does nothing where they already stand somewhere, which is what stops a second walk-in duplicating them and keeps somebody a script moved away moved. The document holds no polygon and no trigger, so the granularity is "the player comes into this space", and an arrival that has happened is state, the same kind as a chest that stays unlocked (q1) — the state is q8's `visited`, read as a condition (`actions[].requires.visited`), and it is deliberately not a flag: the ambush happens once because it happened once, not because the ambush's own entry set something. The source cannot help here — no script in the module creates, gives, takes or destroys an item, and the one script that creates anything at all is the unwired `p1d10_trigger` (§1) — so a thing's only state in the original is a chest's lock, and **the thing half is still open**: nothing grants or removes an item yet (§9, "What is not here"), so a thing that arrives is the same list with a verb nobody has written. What the source does settle is that one arrival is enough to state: the crab's encounter is single-shot (`Reset` 0, `Respawns` 0), and the ambush is written the same way. | #125 |
| 8 | Does a play-through remember where it has been? **Answered for the record and now read.** A save carries `places` — one `{region, location, space, ...}` record per place the play-through has state for, `visited` today, beside `place` and keyed the same way (`SaveSchema.md`) — the flag is set in `Game.show_space()`, the one place a space reaches the screen, collected by `Game.place_states()` and put back by `Game._restore_place_states()`. `Locale.visited`, declared and un-used until now, **is** the record rather than a flag beside one (`UserInterface/Locale.gd`). A place's own record is the shape the rest of a place's state will take, a field rather than a list beside it. The reading that was open is q7's and it has landed: `visited` is a test a condition may ask (`actions[].requires.visited`), so "if it has not been visited, then on entering…" is written on the arriving space itself rather than in the save, and the word for it is the module document's (§11). It is read **before** the arrival runs and marked after it, so the first arrival sees false and every later one true. What settled the record: nothing in the source remembers a place either — every flag the author set is on the speaker (§1) and none is a place — and the `History` singleton, the only thing a play-through accumulates, is memory only. A set of places reached is **the world's state rather than the character's** — the same call q1 asks for — so it belongs beside `place` and not in the character document, which is a sheet and an inventory. It is the one shape here that asks nothing of the module: every move already goes through `change_node()` or `_relocate_to()`/`_set_place()`, and the document already states the map — 22 locations in Ilmatar, 46 distinct ways between them, every one of them reachable, each way a choice on one location's hub whose `goto` names the other location's hub, and every space in the module one id — so a map can be drawn from what is already here. What such a map would be, and what it would be for, is q12. One consequence to know rather than fix: a save keys a place by name (`place_states`), so renaming a location — as `area001` was renamed from "Sebastian's camp" to "a camp in the woods" (§11) — leaves an older save's record for that place matching nothing, and that location's `visited` mark is lost. The same question asked of a creature — has this person been met — the source answers as a flag on the player, which is what piece 3 sets and the save keeps (q1); asked of a place — has this place been entered before — a place's record is shaped for it; and asked of an item — is this chest open, is this thing broken — it is a field on the instance, which is already the world's per-object record (q1, q6). | #127 |
| 9 | **Where does an object's verb answer? Answered: a screen of its own, with the way back made by the engine** (§5) — offered only for a thing whose definition carries an answer the room's own text does not say, whether that is the description a player looks at it with or a use of its own. The words were never in doubt: an item definition already carried `description` (`ItemSchemas.md` §4, §7), `ModuleDocument._validate_definition_words` already checked its shape for items and creatures, and §13's list of what the runtime reads (`name`, `score`, `modifier`, `defend`) showed nothing read it. What decided it: the room's own text is the module's answer for the place and looking at a thing is a second answer to it, so it takes the pane and `Back` puts the room back, which is one `show_space(current_space)` call because the room's options are rebuilt by the render that shows any space. The same answer covers a thing with **several** verbs, which was the open half of it: a thing with one is offered as that verb and the thing, a thing with more is offered as itself and opens a page carrying its description with its other verbs listed under it, so the page is what the thing *is* and looking at it is never one of their buttons — one level, where two would be a page whose only content is that it has a page (§5). What is left of the question: a verb whose whole answer is one sentence and whose right outcome is to stay put — a chest refusing to open — can still say it in the room's own pane, which is what `_relocate_to`'s missing-place error already does with a line, and a container's contents, which were this screen one noun over, are now shown by it: opening a container that holds something shows what it holds, with each thing inside offered by its own replies (§5, and one holder in). What that screen itself does *not* do is move anything: what is inside is still the placement's, and taking it is a second press on the line that screen offers it by (#125, §9). What an `open` will mean where the module's own script said something is #128. A **person** is not offered: a creature definition carries a description too, and the original's radial menu shows Examine on a creature as well, but whether looking at a person is the same verb as looking at a thing is not decided here (§5). Prior thought, neither half of it a decision: the archived `_toArchive/CommandProcessor.gd` answered it by not having a screen at all — `process_command` returned a string that *became* the room's text, so an examine was a line and there was nothing to go back to — while `talk()`, the one verb of its five that was ever implemented (`Go`, `Wait`, `Talk`, `Examine`, `Scream`, `ItemSchemas.md` §12), was implemented the other way, as conversation spaces the module states with the way back stated too ("Ok. I will be going now."). The conversion document settles only how a verb is *offered*, not where its answer goes: `Phase2/Documentation/BCIRPG_Character_Conversion_2025_0427A.pdf` ("presented to player on list of actions. Use Pistol? Selected", quoted in #128). | #125, #126, #128 |
| 10 | **Can two alike things be told apart?** A room's things are named by their definitions and definitions repeat: the Great Hall's three chests are three definitions the converter's table (`Phase2/Tools/nwn_to_module.py`, `NAMES`) names "a chest", and two more of its six containers are "a barrel" and "some jars". As prose that is what the source reads like now — "You can see: a chest, a barrel, a chest, a heap of gold, a chest and some jars." — and as a list of options it is not: three buttons reading `a chest` (each opening `Open` and `Bash`) cannot be chosen with Tab and Enter, and cannot be told apart read aloud. The line before them has the same trouble one notch milder: the tracks in Stephano's camp are three placements of one definition, so the room reads "You can see: tracks, tracks and tracks." — which is true of the source and reads like a stutter, and is why `quantity` on a provision is the other shape §4 records without anything reading it. The source never had the problem because identity was the object the player clicked rather than the word on it (a radial menu keyed by the object: *The Aurora Toolset Manual* v1.06 §8.3.6), which a flat option list has nothing of. The format's answer where the problem has been met — people — is `ModuleSchemas.md` §4's "a definition carries what the blueprint says, a placement carries what the author typed over it": an occupant carries `name`, and it wins over the definition's. A provision carries `id`, `quantity` and `contents` and no name (`ModuleDocument._validate_provision`), so a `name` on the provision is the shape; what is open is the other half — whether the converter reaches for the source's own distinguishing word where it has one (these three instances' `LocName`s are `dinnerChest`, `bathChest` and `JailChest`, and the converter's rule is to claim only what the source's handle says) or leaves the generic word and leaves naming to the author in the toolset. | #120, #125 |
| 11 | **Does a thing or a person have words for the room it is standing in, beyond its name and its description?** Two tiers exist and a third does not. A thing is named in the room's list — "You can see: a chest", built from the definition's `name` by `ModuleText.thing_name` — and answers when it is looked at (a definition's `description`, §5); a person is named in the room's line ("Here: Dog.") and carries a `description` of their own that nothing reads (q9). What neither of them carries is a phrase for the space they stand in — "An oaken chest sits in the corner." — and today the room's own text is the only place those words can live: the converter composes a scene for an area it has no prose for (`_scenery_of` and its `SCENERY` table) and writes hand-made prose for the ones it has (`nwn_area_text.json`), and both are frozen into the text at conversion time, so the words stand whether or not the thing is there and a thing a later piece moves into a space arrives unremarked. That is the fault the scrub's "an animal is caught in rope here, whining" had, and the reason the room's prose now keeps to what a place looks like (§2, and piece 2 of §3). Whose words they would be is the one part already settled one tier up: a *definition* carries what the blueprint says and a *placement* carries what the author typed over it — how an occupant's `name` beats the definition's, and the split q3, q10 and `ModuleSchemas.md` §7 q6 all read — so a room phrase would be the placement's, falling back to the definition's where the placement has none, and a definition whose placements all wanted the same phrase would carry it once. What is unsettled is the shape, and it is not small: these words are a sentence in the room's own voice rather than a name in a list, the built lines have grammar the document states nowhere else (`Here: X.`, the plural "are"/"have", the capital `_sentence` gives a composed line), and a module that could say "a chest sits in the corner" could say it about a person too — which is the only way the document could say anything at all about somebody it will not offer a look at (q9's open half). Nothing is built on this: the room's prose covers the motivating case, the tier would need a row in the toolset's `module_schema.json`, and whether the composed scene should stop being composed at all is q5, which this hinges on. | #125, #126 |
| 12 | **Does the game show a map, and a map of what?** Where the question comes from: the module's own tutorial tells the player to press 'M' for the map and 'I' for the inventory (`The_ship`, Trinculo's line), which is the original's interface rather than this play's, so the sentence is dropped at conversion (`nwn_to_module.py`, `KEYS_THE_PLAY_HAS_NOT`, and the module's notes) and the author's words in the line stand. The tutorial's other instructions for that same machine went **whole**, since each was the whole of its line: Sebastian's three steps — put your weapons in your weapon slot, right-click what you mean to fight, right-click again to cast on it — and `p1_g9_tut_trin`, whose only line was how to speak to people with a mouse, so that conversation is gone with it rather than kept among the conversations nothing carries (`LINES_THE_PLAY_HAS_NOT`). What stands in Trinculo's mouth where the author taught the original's keys is **this play's** own lesson, written by the converter and not by the author, and the module's notes say so: the two keys and nothing else, the ways on and the people written under what a place says of itself, what a fight offers a turn, and the row of the game's own buttons along the top. The author's tutorial is split now — Trinculo teaches the *how*, Sebastian keeps the *why* ("It's more of a last resort than anything else. It's important to know how to defend yourself.") — so a player who walks the ship is taught the play they are in, and nothing on the island tells them to right-click. The original draws one kind of map and knows nothing above it: NWN's Map panel (M) is one area, over the tileset's own minimap images, fogged until the player walks that area clear. A map of a whole module is not in that engine at all — a module that showed one drew it itself, a picture with hotspots, which is authored content rather than anything the engine knows — and the engine's own answer to "where in the world am I" was the area's map and the pins a player drops on it themselves. The level *below* a region is the one that is empty here: a location is a hub and the ways out of it, with no tiles behind them, and the hub already says those ways in words ("Ways on: the headland, the north-east"), so a map of a single location would be a picture of nothing. The region is the level the document has, and q8's answer already describes what a map of it would be: locations as the places, the 46 ways between them as the ways, the converter's `Unplaced conversations` bucket left off because it is not a place on an island, and no x or y (§6) — a graph rather than a picture. Two things make it drawable rather than invented. **The source supplies the coordinates**: the author named the areas as squares of a grid (`E9`, `d9SebastianWest`, `g5BoatNorth`), and `_map_square`/`_compass` read the direction between two places out of those squares — read the way his own names read them, letters west to east and rows counting south, which is what his three compass names say and what his own rooms are a quarter turn from (`MAP_SQUARE`, §2). That reading answers wherever both ends of a way have a square, which is nearly every way; where a room is off the grid, the wall the way out stands on is what the option says instead, and the run names every exit the two readings disagree on (§2) — with the wrinkle that interiors (the castle, the Great Hall) have no square, as they had none in the original either. **And the toolset already draws it one level down**: `regions_canvas.gd` is a card for every space and a line for every choice, a `ChangeLocation`'s line already drawn to the space it lands in, so a region map is the same drawing with the locations as the cards — and the module states every edge already (q8). What is open is what the map is *for*, and that decides the shape. "Where in the world am I" is what the original answered without ever naming a place the player had not been to — fog over the tiles, pins only where they were dropped — so the faithful shape grows: a location drawn when it is first reached, which `visited` already records (q8, #127). All 22 places and all 46 ways at once is the other thing a map can be — a directory, and a spoiler on an adventure whose content is not knowing the island, which is why a shop's map in the original was something players chose to avoid. The app's own rule settles one part of the shape before the drawing does: Tab and Enter are the only keys (`TwoKeyInterface.md`), so a picture with hotspots is out, and a region map has to be read or walked — its places as focusable rows in the same traversal the room's options use, or as a text graph. Nothing is built and nothing is scheduled; #127 is where the visited set it would read persists. | #127 |

## 5. Looking at a thing

The first verb an object has of its own is **look at it**, and it settles the open half of §4 q9:
the answer is a screen of its own with a way back, offered only for a thing the module wrote words
about that the room's own text does not say. It is also the first of the things a thing can be asked
to do, so the same work says how any of the rest is offered and where each of their answers goes.

- **The words are the definition's `description`**, which the format already carries and the reader
  already checks the shape of (`ModuleDocument._validate_definition_words`), and which the original
  read out for the same verb: the area manual's *Description*, shown by the radial menu's Examine on
  a placeable whose `Useable` box is ticked (*The Aurora Toolset Manual* v1.06 §8.3.6). A converted
  module holds them: the author described six things and all six are in the document — the
  sack in Sebastian's camp, "The little sack is made of fine-spun cotton, tightly stitched. You think
  you may have seen Sebastian carrying this as he left the boat.", the bag in the long grass,
  "Wonder what this is doing here?", the two NWN wrote, `sebastianskey`'s "This is a large bronze
  key, oddly flat, as if it fits together with something else." and `it_mring035`'s "A strange
  object", and the two on scenery, which the room holds for their sake alone: the stone door in the
  scrub ("Bound in iron strips, this stone door hangs heavily upon its stout hinges.") and the fruit
  tree in Caliban's ground ("Birds play in the branches above you, chirping merrily."). The tree is
  the one description the original could not show. Every other placeable the author wrote words about
  he also ticked the box on — the sack in Sebastian's camp and the bag in the long grass are both
  `Useable` 1, and the great hall's containers are containers — and the tree alone carries a
  Description with `Useable` 0: ccady found all four of its placements in Caliban's ground unclickable
  in the original on 2026-12-26, which is that unticked box, so the words were written for a player
  and had no way to reach one. The recreation offers the tree and shows the sentence because they are
  the author's and are about that tree, which is the one place the tool's reading of a *described*
  thing (a description makes a thing, §2) and the engine's (*Useable* makes a thing) part company.
  The screen a player reads therefore shows what the original's Examine would have shown (§2's rule on which
  things a space holds is the other half of it). It is `{default, overrides}` like
  `name`, and the game reads the default for the same reason: the overrides are the toolset's.
- **And for three of them the words are the tool's own.** Neither the author nor the module's six
  blueprints describe everything a player can pick up: the bath chest's ring and necklace and the
  jail chest's bracers carry an armour bonus and no prose anywhere in the module, because the
  original's items are described by the base game rather than by the module — a stock item's
  blueprint names a line in the game's shared text table instead of spelling it out
  (`nw_it_mring001.uti`'s `Description` is a StrRef with no text in the file; the paragraph about
  runes is in `dialog.tlk`), and that line is BioWare writing about BioWare's adventure. The
  converter reads the module and not the installation, so no such line is reachable, and these three
  would reach a player as a name and no more, which is thinner than the original played. They are
  described from `nwn_item_text.json`, a table beside `nwn_area_text.json` and read the same way
  (`read_sidecar`), keyed by the definition's **id** rather than by a resref — a definition is what a
  room offers a player, and one id may be reached by several blueprints. It is the last word written
  about a thing and writes only where every earlier one left nothing: the blueprint's own
  `Description`, the author's line on a placement read as words about the thing it sits on
  (`SPOKEN_AS_WORDS`), and the words behind a use (`WORDS`) are all written first, so a thing the
  author described keeps the author's words. The run names each thing it did write, each thing it
  did not because the source described it, and any key naming a definition the module does not hold,
  so a misspelling does not quietly lose its words — the same rule §2's note keeps, that what is
  added rather than recovered is labelled as the tool's, in the run that writes it and in the table
  it comes from.
- **Which things are offered is the module's own answer.** What a space holds is read out as one
  line ("You can see: a chest"), and for a thing with nothing behind it that line is the whole of
  it, so the thing stays prose and gets no option: `ModuleText.doable` offers one only where its
  definition carries a reply — a description to look at, or a use to ask for. A reply the module
  states and says nothing about is a reply all the same: a use is a verb by what it is and not by
  what it says, which is the whole of what a converted module's verbs are (§2).
  Two things placed from one definition are offered **once**, the replies being the definition's and
  so the same replies twice — which is the form q10's question takes here: the Great Hall's three
  chests would be one option, `Examine a chest`. A container's contents are the container's business,
  here as in the line about what is here, so nothing inside a chest is offered with it: what the
  author wrote about the key in the sack and the seal in the bag is reached by opening the container,
  which shows them and offers them the way the room offers what it holds (#126, §9). The
  containers are things of the source's own that
  he wrote about too, so the converted module offers **twelve** things today, each with the replies
  the module has for it: the eight containers and the stone door, each read out as prose where it
  stands and offered as `Examine` (where the author wrote words), `Open` and `Bash` beside it; the
  tree in Caliban's ground, `Examine` and `Bash`; the orange tree in the scrub, the same two, its one
  sentence read out of a `Conversation` box instead of a description (above); and the tracks,
  `Examine` alone — the one thing whose words came
  from the converter rather than from the author, and the one box it read as words instead of
  carrying it as a verb (`WORDS` and `READ_AS_WORDS`, §2). Four of those are scenery, in the
  document only because the author made something of them (§2): the door in the scrub is offered as
  `Examine a stone door` **and** as the way south, which is what it is; each of the two trees is
  placed several times over, and the placements nobody wrote about are prose, since nobody wrote
  about those; and the tracks
  are six placements of a resref the author ticked `Useable` on, which is what makes them a thing at
  all — and the box saying so holds nothing here but the words about the tracks themselves, so what
  a room offers for them is looking at them. What a verb other
  than looking *does* is #128 — nothing here opens, takes or moves anything — so asking for one shows
  the module's words for it where it wrote any, and the game's own where it did not.
  **That door's way south is the original's own, and it works.** ccady opened it on 2026-12-25 and
  it led to Caliban's ground (`ENTERF6`). The door is tag `EXIT`, name "Exit", `nw_door_stone`, the
  one the author's iron-strip description is on; clicking it queues NWN's own open-a-door action (a
  hand on a door, in the action queue at the top left of the screen) and the door takes the player
  through. Nothing in the module refuses it (`Locked` 0, `KeyRequired` 0, no `KeyName`, `TrapFlag` 0,
  `Plot` 0, every `On*` field on it empty), and the recreation's `Go south to Caliban's ground` is
  therefore what the original does.

  **The door carries a trap setting, and it is off.** Six doors in the module state `TrapType` 2 —
  all four `x3_door_stn001` (`BeachToCastle`, `F4ToBeach`, `F6ToF5`, `I3ToBeach`), `ENTER`
  (`x2_doormed2`) and this `EXIT` — where every other placed thing and door states 0, and all six
  carry `DisarmDC` 28 and `OnTrapTriggered` empty. `TrapType` indexes `traps.2da`, and row 2 is
  `StrongSpike` (`NW_IT_TRAP003`), whose script `nw_t1_spikestrc` is `DoTrapSpike(d6(5))`: 5d6
  piercing on the entering object, Reflex DC 15 for half, once. None of it fires: `TrapFlag` — the
  toolset's *Is Trapped* box, and the field the engine reads — is **0** on every one of the six *and*
  on the stock blueprints they are copied from, and of the install's 86 stock doors (23 of them
  `TrapType` 2, 6 `TrapType` 1) not one is armed. The author picked a trap type and left it
  switched off, which is also how Bioware shipped the templates. So there is nothing here to model
  and no fidelity gap: ccady walked through `EXIT` on 2026-12-25 and took no damage, which is what
  the data says should happen.

  An earlier version of this paragraph claimed the opposite — that the door could not be opened
  because no square beside it could be stood on — and the mistake is worth keeping, because reading
  a tileset is where it comes from. The scrub is `ttd01` (Desert), eight-by-eight, and **both** of
  its doors stand in the *same* tile: index 80, `ttd01_p11_01`, the facade of an oasis whose other
  tile is the waterfall `ttd01_p10_01` (its model carries `Waterfall28`). The two oasis corners
  carry it with `Tile_Orientation` 3 and 1 — 180° apart — so the doors' tile-local positions are
  mirror images, and a walkmesh sample taken at a door's own world coordinates **without applying
  its tile's orientation** reads a different part of the model entirely. That is what happened: the
  two mirrored doors landed on different faces, one of them a `NotDefined` face metres above the
  floor, which reads as a door hanging in mid-air. With the orientation applied the two doors agree
  with each other — which is the whole point of applying it — and the face under them is one the
  surface table calls unwalkable (`Obscuring` or `NotDefined`, depending on which of the two mirror
  readings of a 180° you take; both are Walk 0), which is what a doorway is: a door is opened from
  beside it, and the walkable `Dirt` floor of the oasis lies a metre or two away at the same height.
  The lesson for anyone measuring this module: a tile model is placed by
  `Tile_Orientation` as well as by `Tile_ID`, and a walkmesh ships as ASCII in NWN:EE, so both are
  readable out of the install rather than guessable — `Phase2/Tools/nwn_base_data.py`, types 2013
  and 2016.
- **One verb is a whole button; several are a page.** A thing with one reply is offered as that verb
  and the thing — `Examine a chest` — because a button that said only `a chest` would make a player
  open a page to find out it holds one line. A thing with several is offered as itself, and its own
  page lists them (`Game._add_thing_options`, `Game.show_thing`): a row of buttons reading `Examine a
  chest` and `Search a chest` says the thing's name twice, while one button reading `a chest` says it
  once and opens the rest.
- **A thing's own page.** The page is what the thing *is* — its description, and its name where the
  module wrote none, a page having to say something — so looking at the thing is what the page is
  rather than one of the verbs on it, and `Examine` is not repeated among the buttons underneath.
  Those buttons are the definition's own uses, by the verb alone (`Search`), and the way back is
  last. One level, where the naive shape would be two: `a chest` → `Examine` → the description.
- **Opening a container shows what it holds.** The one verb whose answer is records rather than
  words: a container's contents are a list a player must act on rather than a paragraph to read,
  which is what q9 left open about them and what #126 asks for. The container's `open` shows a screen
  of the room's own shape — the module's words for the use where it wrote any, the game's own sentence
  where it wrote none, the line about what is inside it built from the records the way a room's own
  line is (`ModuleText.what_lines`), and each thing inside offered by its own replies
  (`Game._add_thing_options`, which the room and the container both read) — so the key inside the
  sack and the seal inside the bag are looked at where they lie, and a thing with nothing to say about
  it stays prose in the line above them. `Back` leaves the container altogether, as it leaves any
  thing, and a container holding nothing — the barrel, the jars, the gold heap — is answered as every
  other wordless verb is: "You open a barrel. Nothing happens." A container the module wrote words
  for is answered with them, with what is inside built below.
  The verb is the module's own word and not a new one: `uses[]` states `open` on each of the eight
  containers the converted module holds, so the game names that id (`ModuleText.OPEN_VERB`) exactly as
  it names `examine` for the description, and reads the meaning it needs from it. It is the first use
  the game reads for something other than its words, and it is the whole of what q9 called "this
  screen one noun over": a thing's answer is a screen, and this one screen's content is a list.
  What is inside is read off the placement the space states (`ModuleText.holds_of`), depth-first, so a
  container inside a container is found the way the one holding it was — the chest inside the sack
  answers from the room — and the reading is of the same records the room itself is built from. Its
  limits are the ones the rest of this work already has: two placements of one definition are read as
  one, so a container placed twice in a room shows the first one's contents (q10), and nothing is
  taken out or put in — every option inside is a reply about the thing where it lies, taking one is
  #125, and a chest opened twice shows the same list. A container nobody offers to open is also still
  shut: a definition that states no `open` is not given one, so what it holds stays out of reach — the
  room's rule (a thing is offered by what the module states) is unmoved by this.
- **A use is a verb of the thing's own.** `uses[]` is already in the item format (`ItemSchemas.md`
  §8), its id **is** the verb — `search`, `drink`, `play` — and its label is that id as the module
  spelled it, capitalized. Its words are `description.success`, with `{Name}` where the module left
  a place for the thing's own name (`ModuleText.use_text`) — the first reader the placeholder has
  ever had: the hand-written demo module writes it, and nothing read it before. The other two
  messages are unreachable here, and deliberately not shown: nothing rolls, so `failure` has no way
  to arrive, and nothing counts a pool yet, so neither has `empty` (#128). A use the module wrote no
  words for is offered all the same, and answered in the game's own words: what the module states is
  the verb, and what it says is what the game falls back on when it says nothing — "You open a
  chest. Nothing happens." (`Game.NOTHING_YET`) — so a button never opens a blank screen, which is
  the thing the other reading would have been protecting against; `open` alone is answered with
  something else, because the game reads that one verb for what it can act on (the bullet above).
  That the sentence is the game's is
  the exception to the rule that the words are the module's, and it is deliberate: the module has no
  words for these verbs at all, and what they *do* is #128. The converted module writes no worded
  use at all, and its one line of the converter's own is the tracks' — not as a use's message, the
  box behind them having nothing else in it, but as the definition's description, and the line came
  through `WORDS` for the same reason either way: the source's script is not in the module for
  anyone to read, so where the scene says plainly what a thing's own words are, the converter says
  it once and the screen shows the module's words like any other (§2, §6).
- **The screen is a screen.** `Game.show_verb` puts the module's words where the room's text was,
  because the pane holds one block at a time (`Game.add_response_to_game`) and an answer is a
  paragraph a player has to be walked back out of. The option that reached the screen already named
  the thing, so nothing names it again, and a module whose prose is meant to read as an answer —
  "You examine the chest and notice that it is locked with a golden lock that looks like a heart." —
  writes it that way. The one exception names the thing again on purpose: where the module wrote no
  words for a use, the game's own sentence has to say both what was asked and what came of it, and
  the button that reached the screen named them both (`Game.NOTHING_YET`). The way back is one
  option, `Back`, and it renders the room again through
  `show_space`, the one place a space reaches the screen, so the room comes back as it was: its own
  text, its own options, and the thing offered once more. `Back` leaves the thing **altogether**,
  from however deep the play went inside it: the page was how the player got in, and the room is
  what a verb of a thing returns to, so there is one way back per screen and no stack of them.
- **It is not a place.** Nothing is marked (`Locale.visited`), no entry is added to a save's
  `places`, and no autosave is written for any of these screens (`SaveSchema.md` is unchanged by
  this). The way back is an arrival at the room the player was already standing in, so it marks and
  saves as arriving anywhere does — both already true of that room, so what is on screen changes and
  the file does not. A save written while a player is looking at something records the room.
- **Three destinations the game makes for itself.** An option's destination is normally the id of a
  space the module wrote, and a module's gotos are checked against the spaces its own document holds,
  so the game's own destinations are prefixed with words no space id begins with — `VERB:<item
  id>:<verb id>`, the answer to one thing; `THING:<item id>`, the thing's own page; and `BACK:`, a
  token with nothing after the colon for the way back — the way the conflict system's `CONFLICT:`
  tokens are. `Game._on_option_pressed` is the one place the answers are told apart, and
  `Game._do_verb` the one place a token is taken apart, so the ids cannot be read back out of step
  with the way the option wrote them.
- **What is not offered, and why.** A **person**: a creature definition carries a description too,
  and the original's radial menu shows Examine on a creature as well, but a person is reached by the
  conversation they carry and whether looking at one is the same verb is not decided here. Nor is
  anything that would have to *do* rather than *say*: `uses[]` is read for its words and nothing
  else — no use is rolled, no pool counted, nothing taken or moved — so `failure`, `empty`,
  `resolution` and `aspects` are all still #128's. One verb is read for something more, and only
  where the game can act on it without deciding anything: `open` on a container that holds something
  shows what it holds (the bullet above), which is a reading of records the module already states and
  no use's effect. Otherwise the verbs `open`, `use` and `bash` are
  the module's own word for a use and not a vocabulary the game has learned: it offers whatever verb
  a definition states, shows the words the module wrote for it or says that nothing happened, and
  what opening, taking or using will *mean* beyond that is #125, #126 and #128. And the
  **other branch of q9** is still there for a verb whose whole answer is one sentence and whose right
  outcome is to stay put — "The chest is locked." — which is what `_relocate_to`'s missing-place
  error already does with a line.
- **What `bash` did in the original, and what it does here.** It is the one verb in this module whose
  original meaning is not words at all: bash is an attack on the thing. The damage is what a weapon
  and a Strength modifier would do to a creature, taken off the thing's `Hardness` first and its
  `HP` after, and `Plot` 1 makes a thing immune however hard it is struck — the toolset's own rule
  (*Aurora Toolset Manual* v1.06 §8.3.1 G, "bash it while it is not a plot"), which is what the
  converter read as the verb. So the module offers `bash` on exactly the things whose placement
  states `Plot` 0 — the eight containers, the stone door and the two orange trees, which are the
  eleven placed things the document states a use on (`tracks` states none, and the four potions are
  item definitions rather than placements) — and the placements that state 1, the tracks
  among them, are offered nothing of the kind. The numbers are the source's own: every container (the
  three chests, both loot bags, the gold heap, the barrel, the jars) states `HP` 15 with `Hardness`
  5 — one loot bag's hardness is 0 — the two orange trees the same, and the doors `HP` 60 with
  `Hardness` 8 (`nw_door_stone`) or 15 (`x3_door_stn001`, `x2_doormed2`).
  Those numbers are the document's now and not only the source's: the converter carries them onto
  the definition as `aspects.breakable` — `hp`, and the `hardness` a blow is blunted by first — on
  the twelve kinds it reads them for (the eight containers, the two orange trees, the tracks, and
  `nw_door_stone`, the one door resref this module defines a kind for; the other two doors' numbers
  reach no definition at all), so the author reads and changes them in the item window beside the
  verbs (`ItemSchemas.md` §3, §4, where the group is the tool's own and not the wireframe's — the
  questionnaire has no such field). A kind whose placements disagreed would be reported and left
  without the aspect rather than given one of the two, and the aspect says no more than the
  numbers: whether a thing can be bashed is its `bash` use, which is why the tracks carry their 15
  and 5 and offer none. Nothing reads either number at play — the damage coming off them is #128,
  as this bullet's own ending below says.
  Three things happen when the HP runs out, and this module means all three.
  **It opens what it breaks.** A destroyed container drops everything it held on the ground where it
  stood — the engine's own behaviour, and what the `BodyBag` column of `placeables.2da` is for, the
  bag left behind. What is inside a container is not asked whether it is droppable; being in the
  container is what counts. The dinner chest is the case that carries weight here: `Locked` 1,
  `OpenLockDC` 18, `KeyName castleKey`, and `castleKey` is placed nowhere and given by no script, so
  the author's own way to the Odd Journal inside it is to break the box. Bash is not scenery in this
  module; it is the way past a dead end.
  **It pays out, and only for a craftsman.** The scrub's `EXIT` door carries `OnDeath
  x2_door_death`, which is `craft_drop_placeable()`: `GetLastKiller()` valid means a creature struck
  it down rather than a script ending it, and then `craft_drop_items(oKiller)`. That drops nothing at
  all unless the basher's *Craft Armor* or *Craft Weapon* rank is above 5 (`MIN_SKILL_LEVEL`), "to
  prevent clutter for players who have no interest in the crafting system", and otherwise what the
  object's own appearance says it holds: the door's is appearance 0, *Generic* in `doortypes.2da`,
  and row 0 of `des_crft_drop.2da` reads `x2_it_cmat_iron` with `Door_Num` 1. So a bash by a
  craftsman puts **one iron** on the floor where the door stood — a `craftbase` item, base item 112,
  `Cost` 10 — and the wooden door types in that column read `x2_it_cmat_oakw` (oak) instead. It pays
  for being bashed and not for being opened, and not for being unmade by anything but a creature: a
  script's `DestroyObject` leaves `GetLastKiller()` invalid and drops nothing.
  That iron is BioWare's rather than the author's — `nw_door_stone` ships with `OnDeath
  x2_door_death` in the install, while the scrub's `ENTER` (`x2_doormed2`) and its `x3_door_stn001`
  doors ship with none — and it is not the module's only iron. The great hall's five mirrors
  (`x2_plc_mirror` four times, at `HP` 10 and `Hardness` 0, and `x2_plc_mirror_lg`) carry `OnDeath
  x2_o2_dead`, which is the same `craft_drop_placeable()`, and their appearance rows read the same
  `x2_it_cmat_iron`: cheaper iron, five times over, in one room. What lives only on creatures is
  *leather* (`x2_it_cmat_leath`) — the injured animal in the scrub and the panther tagged
  `plotMirror` — so in this module iron is only ever got by breaking something that was standing in
  the world.
  That makes the door the worst of the three bargains: `HP` 60 through `Hardness` 8 for one
  component, against a mirror's 10 and 0 for the same one, and the dinner chest's break, which is
  the only way to a thing nothing else reaches. The door states no `Plot`, so the original let a
  player do it, and what it costs beyond the door is not something the data says — builders report
  that a dead door still carries its transition, which is why flagging a door *plot* is how an
  author protects one, but nothing here has tested it.
  **It erases for nothing.** The two orange trees state `HP` 15, `Hardness` 5 and no `On*` script at
  all: break one and there is nothing behind it and nothing dropped. Destruction with no trade, which
  is all `Plot` 0 buys a tree.
  What the recreation does instead is the verb without any of the meaning: it offers `bash` where the
  converter's rule says to and answers with the game's own sentence — "You bash an orange tree.
  Nothing happens." — the same #128 the bullet above ends on, `uses[]` being read for its words and
  nothing else. The data for building the rest is here rather than a guess (`HP`, `Hardness`, `Plot`,
  the thing's own `On*` handler, and what the placement holds), and the shape the source gives it is
  one reading of one use: a bash that reaches the HP takes the placement away and puts what it held
  on the floor, running that handler as it goes. Three dynamics under one verb, and the honest model
  of them is one reading and not three.

## 6. What is not needed

- **Coordinates.** One NWN area is one square; a placement here is "in this room", not "at this
  position" (`ModuleSchemas.md` §6). Nothing in this work needs an x and a y.
- **The engine's own scripts.** `nw_c2_default*` and `x2_def_*` are NWN's creature behaviour,
  not this module's: they are read, counted and left alone — but the name is not the proof. The
  author kept a stock name for a script of his own (`nw_c2_amnesty`, below), and the container
  is what tells them apart: this module ships a source for every script he wrote or touched and
  ships the handlers he never opened not at all.
- **Factions, reputation, and combat on demand.** The source can be swung at anywhere. `repute.fac`
  gives this module twelve factions — NWN's five and then one per named character (Trinculo,
  Sebastian, Stephano, King Alonso, Ariel, Prospero, Caliban) — with 141 rows of reputation
  between them, so a creature that holds the victim friendly joins in: King Alonso's faction
  holds Trinculo, Sebastian and Stephano at 100 where theirs hold him at the default 50, which
  is why it is the king who comes when a player attacks one of the crew. And `nw_c2_amnesty` is
  the author's own `ScriptEndRound` on eleven creatures, all four on The ship among them: his
  header says it "provides 'amnesty' for combat if a player withdraws", and every round it puts
  the player's reputation back to 50, clears the personal reputation, clears the creature's
  actions and makes the player a temporary friend — so Trinculo stops rather than fights back.
  (The two creatures that keep the stock end-of-combat script are Prospero, the fight the module
  does stage, and the injured animal.) A fight here is instead a reading of a script the author
  wrote to *cause* one (§3), opened on a space of its own, so a bystander is not attackable and
  nothing would join: the play carries the fights the author staged and not the freedom the
  engine gave a player to start one. The faction table itself *is* read, and the run prints it
  (`faction_table`, `hostile_factions` — §8's one fight is a placement in a faction the table
  says means one) — but only its names and parents. What is read of it stops there: the 141
  reputation rows are not read, so nothing here knows the king wants the crew kept alive, and
  `ScriptEndRound` is not one of the fields the converter collects at all, so the amnesty script
  is invisible twice over — unread, and wearing a name the report would pass over as stock.
- **Bytecode.** A module document runs no script, and nothing here reads a `.ncs`: where a
  script exists only compiled, there is nothing to convert. This module ships the source of
  every one of its scripts, which is why the vocabulary above could be read at all.
- **Entering a place, as an area's own event.** All 21 area files carry no `On*` field, so there is
  nothing of the area's to convert; a space's text is shown when the player arrives, which is what
  "on entering" would have meant for the text. What *does* fire on entering a place here is an
  encounter — a different object, not the area's — and that is §4 q7.
- **Scenery, as anything but prose.** NWN has no scenery object to model: one of the toolset's
  nine categories of objects is placeables, and scenery is what a builder calls one with the
  `Static` box ticked — it "becomes part of the tile where it is located and no longer interacts
  in the module in any way", and a script assigned to it "will not run" (*The Aurora Toolset
  Manual* v1.06 §8.3.1 G). A placeable has no verbs of its own either, which the same chapter
  spells out: a player can use it (`OnUsed` fires only with `Useable` ticked, and only while the
  object is not also a container), open it (a container's click opens the inventory instead), bash
  it while it is not a plot, or examine its name and description — and the manual gates examining
  on that same `Useable` box. Everything else is a script the builder attaches; a `Conversation`
  on a placeable is inert until an `OnUsed` script starts it (§8.5.1), which is why the converter
  reads a placeable's events beside its dialogue. So the dragon's skull in Caliban's ground —
  `Static` 1, `Useable` 0, `HasInventory` 0, every event field empty, and `Conversation`,
  `LocName` and `Description` the same — cannot be clicked, examined, opened or used by anyone,
  and a player who somehow took its 15 hit points would be told nothing. It is exactly the prop
  the manual says to make static, and there is nothing here for the document to hold. What would
  make it a record is the source's own lever rather than our code: tick `Useable` and then
  `Has Inventory` (the toolset allows the second only after the first) and the converter carries
  it as a provision (§2), which is how the great hall's barrel and jars came in — empty
  containers, carried for being containers and named in the room's own line. Ticking `Useable`
  alone is enough for the same reason and gives a verb instead of an inventory: it is the one box
  ticked in this module — the tracks in Stephano's camp and the
  scrub, six placements of one resref in two areas, a plot (`Plot` 1, so no bashing) that a player
  can follow. The converter carries them as a provision (§2), which is
  the whole run: a room says what it holds, and what reaching for them finds is a script's
  business rather than the document's. That script is `x1_tracks_used`, the
  stock Shadows of Undrentide one-liner: it takes the placeable's own tag and makes the player
  speak the conversation of that name (`SpeakOneLinerConversation(GetTag(OBJECT_SELF))`; the
  toolset manual describes the same tag-named one-liner for triggers). The module names the script
  on all six placements and ships neither it nor any conversation named `tracks` — none of its 17
  dialogues has that resref — so in the Phase 1 module clicking the tracks did nothing at all. A
  box with nothing behind it is not a verb here, so the converter read it as what it does hold:
  the author's scene in words, and words about the tracks themselves, which is a thing's
  description (§2, `READ_AS_WORDS`). The line the page shows is therefore the converter's own, from
  `WORDS`, and says only what the
  module has: the dog, its rope, and the two rooms the tracks stand in — offered as `Examine
  tracks` on the room's own row of options rather than as a verb of the toolset's. That line stands
  in for one a player of the original read instead: examine the tracks in Neverwinter Nights and the
  box says "These tracks look to have been left by a humanoid creature." — BioWare's own words for
  the stock prop, which the module neither names nor describes (the placement's `LocName` and
  `Description` are both empty, the module ships no `tracks.utp` and declares no hak, and the
  sentence is in the game's own `dialog.tlk` rather than in the module at all). The author's scene is
  the better authority, so the stock sentence is deliberately not carried (2026-12-25: "the author is
  better"). The scene's real
  interaction is the dog's, and that is the module's own writing: The scrub holds the injured
  animal, whose conversation offers to help it — the document carries that beside the tracks, with
  the author's words, since recreating the Phase 1 game is what this is for. The rope line is spoken
  rather than written on the creature — `p1_f7_inj_dog` has the animal whine and "This canine seems
  to be caught in some rope hindering its movement." for the player's own reading of it — so
  examining the animal in the original shows BioWare's dog description rather than anything the
  author wrote, which is the same choice as the tracks' and made the same way. Its endings come
  through as well, and are the one place reading a script had to change the shape of what it says:
  `rundoggy` walks the animal off to a waypoint the module ships, and a document has no
  coordinates, so an ending that runs it says the dog is gone (§3) — which is what a player watching
  it run comes to anyway — while the kill ending's own script says the animal died, which a document
  can state, and now does (§8).

## 7. What holds it

- `test_scripts/module_placement_test.gd` — 118 checks over the converted module: that it reads
  and validates, that every record is the shape the schema states and a definition id is in the
  item schema's alphabet, that a person's conversation is one their space actually offers, that
  a container holds what was put in it and says how much that is — the most things any one
  placement of it holds, or 1 where nothing is placed in it, read off the placements rather
  than taken from the converter's word for it, that the things the original left in its holders
  are the things the document holds (the key inside the sack in Sebastian's camp, the seven
  things in the chest by the jail), and that the game's own reader reaches every one of those
  containers from the space the play stands in, taking what each holds off the placement that
  names it — which is what opening one shows — that the module is self-contained — **every** placement and
  every occupant names a definition its own section holds, a stock blueprint included — that the
  names the source could not give are the converter's table's (a gem is "a gem", a seagull is "a
  seagull", a traveller is the appearance whose source word is a slur, and the one resref with no
  word of its own is named for what the crab equips it as), and that the
  words come from the records: every space holding what is here states who is here, none of them
  writes the sentence itself, the line the game builds for one names everyone the module named
  there, nobody standing in a space is left nameless, and every thing it holds is named in the
  line built for the room it is in — one of those names being the word its own id already says
  ("tracks"), which the check reads off the definition rather than off the words. And that the
  author's own words and the toolset's own boxes came through: the six things a room holds words
  about — every one of them a description of his — and the two more it holds words about by other
  means: the tracks', which is the converter's, and the scrub orange tree's, which is his own line
  read out of a `Conversation` box instead of a description; the four pieces of scenery the
  author made something of being recorded in the rooms they stand in (the stone door in the scrub,
  the fruit tree in Caliban's ground — the only one of the seven trees of its kind that anybody
  described — and the orange tree in the scrub, whose one line came out of its `Conversation` box,
  the only one of the five of its kind that anybody wrote on), the door's way out still offered
  beside its `Examine`; and twelve things offered in
  all, each with the replies the module has for it —
  the eight containers and the door opened and bashed, each tree bashed, the tracks looked at and
  nothing else, their box being the one the converter read as words rather than carried as a verb
  (`READ_AS_WORDS`) — every use of them wordless, for `Game.NOTHING_YET` to answer. And, on top of all of that, the dog: that its conversation's own
  scripts came through the converter — the two `Talk to Dog` options and the condition each asks,
  the two openings they go to, the `SetFlag` of `WeMet` standing on the space the animal whimpers
  on, three of the conversation's four endings carrying `MovePerson` of the animal and the fourth
  carrying the `KillPerson` its own death script asks for (§8), and the kill
  ending's text being the author's — the shore Sebastian waits on being read the same way, its
  one `Talk to Sebastian` now the three states the source's starting list picks between, each
  stating the whole state it belongs to, the boat line's included (§8) — and then the document as a
  whole, which is the check that
  would catch the next script read wrongly: **16** options in it ask a condition — one of them a
  fight, `Attack Prospero` — none of them
  asks after a flag nothing sets (bar the boat line's, which is asked after, set by a script the
  module ships compiled, and kept as the source lists it), every flag asked about is asked on both
  sides (set, and unset), and exactly two flags are set anywhere in the document.
  `XDG_DATA_HOME=$(mktemp -d) DRI_PRIME= godot3 --no-window --path . -s res://test_scripts/module_placement_test.gd`
- `test_scripts/dog_test.gd` — 32 checks on the dog, played rather than read: it walks the shipped
  module from the ship to the scrub by label and finds the animal there, with exactly one `Talk to
  Dog` offered and nothing marked yet; pressing it gives the whimper and `WeMet` set to 1, and a
  save taken there carries the flag and no moves; helping the animal gives the author's release
  line and takes the dog **out of the module**, which the record says and the room then shows —
  its words about the place, no line about anybody at all, and no `Talk to Dog` either.
  A save taken after that carries both blocks, and
  loading it leaves the dog gone; loading the mid-conversation save puts it back in the scrub with
  the mark still set, and the `Leave the animal alone` branch still finds and removes it. The kill
  branch is walked the same way and ends differently in the record: the author's kill line, a move
  record with no place and `dead` true, the room saying nothing about anybody either way, a save
  carrying the death, and a game opened from that save finding the animal **dead still** — which is
  the whole of what telling a death from a departure buys (§8). The one
  state a faithful play-through cannot reach — `WeMet` set with the dog still standing there, since
  every ending of the source's conversation runs `rundoggy` — is reached by taking a save
  mid-conversation rather than by fabricating one.
  `XDG_DATA_HOME=$(mktemp -d) DRI_PRIME= godot3 --no-window --path . res://test_scripts/dog_test.tscn`
- `test_scripts/conflict_test.gd` and its scene — 20 checks on what a module says about a fight and
  what the play keeps of it, against a module written for the test: a crossroads holding two people —
  one whose definition carries a `fight` block and one whose does not — a fight space for each, a
  space the first fight returns to with a wound on it, and the crossroads again beyond that. Played
  rather than read, the way the character sheet test drives a conflict: the room offers a fight for
  each person standing in it, at the module's hit points, capability scores and point of surrender
  rather than the demo opponent's; a hit that leaves the opponent at that point ends with their
  giving up and not their defeat — the hit points are set directly, because the ending is under test
  and not the dice, and the same hit without the module's number is checked against the demo
  opponent's defeat; the fight's one way out returns the play to the space it named; the next room's
  own words wound the player, spend the play-through's hit points and are stated on the box beside
  the play, and a save taken while that wound is the last thing to have happened carries it; a person
  with no `fight` block is fought with the demo opponent's numbers and gives up at no point; and a
  fight can still be left by fleeing, which returns the player to the room.
  `XDG_DATA_HOME=$(mktemp -d) DRI_PRIME= godot3 --no-window --path . res://test_scripts/conflict_test.tscn`
- `test_scripts/state_test.gd` — 30 checks on the two shapes themselves, against a module written
  for the test (two rooms, a flag, and both forms of a move), so that each rule is checked where
  the converted module can only show one instance of it: a flag nothing has set reads as 0 and the
  pair of options flips once `SetFlag` has run; a condition asking several things at once is
  offered only with every one of its tests met, one failing test being enough to keep it away;
  an option asking for somebody who is not here is
  not offered, and is offered once they arrive; `MovePerson` with nothing after the name removes a
  person, and with region, location and space it moves them — so the destination's gated option
  appears and the room names them — and both go into the save in the order they happened and are
  replayed on load. Then the stale records: a save whose blocks are erased opens as the document
  states, a move naming a person the module does not place and a move naming a place it does not
  have are both passed over with the person left standing, and neither reaches the new save's
  record.
  `XDG_DATA_HOME=$(mktemp -d) DRI_PRIME= godot3 --no-window --path . -s res://test_scripts/state_test.gd`
- `test_scripts/module_text_test.gd` — 58 checks on the one place a module's words become the
  player's: the tokens a module names the character with, and the lines built from a space's
  records. Where a person's name and dialogue come from, that a space whose records hold nobody says
  nothing about anybody — exactly as one whose records say nothing does, the two shapes differing
  in the record and not in the words — that the lines go where the converter's own words
  went — before the `Ways on:` line, or at the end where there is none — what a person shown as a
  kind is called and how the sentence that opens with one begins, and the same for the things: a
  name where the module has one, the definition's id where it has none, one line for them all,
  after the people, and the prose untouched where the space holds nothing. Then which of those
  things can be asked to do something: the words shown when one is looked at are the definition's own
  `description`, a definition without one says nothing, a description with nothing in it is not
  words, two things placed from one definition are offered once, and a thing with nothing said about
  it is read out and offered nothing. Then the verbs themselves: looking comes first and the
  definition's own uses after it, a use's words are its `success` message with `{Name}` filled from
  the definition and nothing read from `failure` or `empty`, the label is the id as the module
  spelled it, a use is a verb whether or not the module wrote it any words at all, and a thing with
  no verbs has no page. And what a container holds when it is opened: read off the placement the
  option names, a container inside one found the way the one holding it was, and a container holding
  nothing, one the holder does not state and a holder that states nothing all reading as nothing.
  `XDG_DATA_HOME=$(mktemp -d) DRI_PRIME= godot3 --no-window --path . -s res://test_scripts/module_text_test.gd`
- `test_scripts/examine_test.gd` — 48 checks on asking a thing in a room to do something, played
  rather than read: a module written for the test holds five rooms — one with a thing the module
  describes, one with a thing it says nothing about, one with a thing it describes *and* gives a
  use, one with a thing whose only reply is a verb it wrote no words for, which is what a
  converted module carries, and one holding three containers — and the test walks all five. The
  option is offered after the space's own, named the way the
  room names the thing and carrying the definition it was placed from and the verb rather than a
  space; pressing it shows exactly the module's description with the room's text replaced and `Back`
  as the only option, leaves the play in that room, marks no place and writes no save; `Back` puts
  the room's own text and options back, which is the arrival it always was, so that is where the save
  is written. The thing with two verbs is offered as itself instead, and its page says what the
  module wrote about it, lists the other verb by name with `Back` last, is no place either, and its
  use answers with the module's own words with `{Name}` filled in; `Back` from there leaves the thing
  altogether. A room whose one thing the module wrote nothing about offers nothing to look at. The
  wordless verb is offered the same way any other is — `Open a hatchway`, the verb and the thing —
  and its screen says what came of it in the game's own words, "You open a hatchway. Nothing
  happens.", with the way back. The last room holds three containers, and the test opens all three:
  the one holding a seal and a key shows the game's own sentence and then the line a room builds for
  what it holds, with the seal offered by its own replies there (pressing it shows the module's words
  for it, and `Back` from it is the room, one holder deep) and the key — the module having written
  nothing about it — prose in that line; the one holding nothing is answered with "You open some
  jars. Nothing happens."; and the one the module wrote words for is answered with them, with what
  is inside built below, its container inside a container offered like any thing and opening it the
  same screen again — found two holders in from the room, and left by the same `Back`. None of those
  screens is a place either, and none writes a save.
  `XDG_DATA_HOME=$(mktemp -d) DRI_PRIME= godot3 --no-window --path . res://test_scripts/examine_test.tscn`
- `test_scripts/inventory_test.gd` and its scene — 80 checks on what a character carries and what
  it does for them, played rather than read (§9): a module written for the test holds a room with a
  lantern, a door, a chest, a shield, a blade and a scroll, the chest holding three things, and the
  character is the test's own (BFRPG, fifty percentiles and a Health of 22). A new game is where
  the module's provisions become the play's own things — one instance per provision, what a
  container holds placed inside the container's instance, the four of the six the module marked a
  player's to carry off, and the room reading all six out — and a save written before this
  feature changes nothing: a save with nothing in its `instances` opens with nothing, and no
  loaded save lays the provisions out a second time. Take is offered on the thing the module marked
  a player's to carry off and on each line of what the chest holds, never on the door; it moves the
  record out of the world's `instances` and into the character's `inventory`, where it states no
  placement, and the room's own line stops naming it. The Inventory option appears with the first
  thing carried as one more option in the room, so Tab reaches it and Enter opens it; the page is
  the room's own options list drawn from what is carried, each thing opening its verbs — Examine,
  the definition's own `Use` per verb id, `Equip` where the definition carries an `equip` aspect,
  and `Drop` — and Drop puts the instance back in the space the character stands in. Wearing the
  shield moves both tallies a fight rolls — `defence_percent()` and `attack_percent()` — and writes
  nothing: `player_capabilities` and the `Defense` `set_defense()` derives are the same before and
  after equipping, unequipping and a save. Drinking the potion heals no further than
  `health_max()`, spends a charge, and is refused in the use's own `empty` words where there is
  none; a use written `consumes: true` — the flask, which is the shape the converter writes for a
  potion it met inside a chest — takes the thing itself instead, charges or none. And a save and a
  load brings back the world's instances, what is carried, the `equipped` flag, the charges spent
  and the hit points, with the room saying exactly what was left in it.
  `XDG_DATA_HOME=$(mktemp -d) DRI_PRIME= godot3 --no-window --path . res://test_scripts/inventory_test.tscn`
- `test_scripts/module_document_test.gd` — the reader's own checks, which now include the
  creatures section, the items section and a space's occupants and provisions: the records are
  carried onto the `Locale` with their kit, a space with no `occupants` key carries nothing rather
  than an empty list, `creature_definitions()` and `item_definitions()` answer by id, and a person
  or a thing placed from a definition the module does not hold — with no tag, or with a name that
  is not the shape the game reads — is refused. It reads a person's fight the way the game does
  (§8): a `fight` block loads and its numbers ride on the definition a conflict reads them off,
  while no capability scores, empty ones, a score that is not a number, one above 100, no hit
  points, none at all, a `yields_at` that is not a number of hit points and a `fight` that is not
  an object are each refused with the field named. And it reads the two actions that change the
  play-through's own state, where no flag stands for it: `KillPerson` with nothing to kill is
  refused because a death names the one person it takes away, and `DamagePlayer` with a word in its
  parameter is refused because a wound is told in hit points — one point of it being a wound a space
  can deal.
- `test_scripts/game_start_test.gd` — the instanced game, where the records and the definitions
  meet: that the opening space of the module a new game starts on (a hand-written one, which
  says nothing about who is here) reaches the screen as it was written, with no line added to it.
  `XDG_DATA_HOME=$(mktemp -d) DRI_PRIME= godot3 --no-window --path . res://test_scripts/game_start_test.tscn`
- The converter's own run, which reports what it read and refuses a document the game would.
  It reports no unresolvable reference now: the file it writes holds no reference its own two
  sections cannot resolve, in items or in creatures. It says how many definitions it named from its
  `NAMES` table, and would list anything it could not name at all, so the author knows where the
  table wants a word — nothing, today. It names every container with the count it gave it, that
  being the one field of a record the source has no word for: the items schema asks a container
  for the most things any one placement of it holds, or 1 where nothing is placed in it, and
  the run writes that count rather than leaving it for the toolset to fill in after it — eight
  today, from the empty jars, barrel and gold heap's one apiece to the jail chest's seven. It
  also says how many definitions carry words a room will
  offer to look at (eight, today: the six the author wrote, the tracks' line of the converter's, and
  the scrub orange tree's one line read out of its `Conversation` box),
  and which of them it placed as scenery rather than found: four —
  the stone door, the two trees and the tracks, each with how many areas and placements wear that
  resref, since the
  words are the kind's — the trees are what that count is for. Then the verbs the original
  offered on a thing besides looking at it, carried as the definition's own uses (eleven definitions,
  today: every container, the door and both trees — the twelve things the source states a verb of,
  less the tracks', which is the one it read instead of carrying), and the placements of
  one resref that disagree about which they give, which are defined with none rather than one of
  them — nothing, today. Then every word of the tool's own that reached the document, the source's
  script not being there to say them — the tracks', today: the run names the box it left behind and
  the definition it gave the words to, so the author can see that those words are the converter's
  and not in the source's mouth. And a conversation the author left in a thing's `Conversation`
  box, where the box holds one line and nothing behind it, so the line stands as the thing's own
  words instead: the run names the conversation, the tree, the room and the line it read, that
  being the tool's reading of a box the engine would have played as a talk (§5). An author's words are only
  listed as having nowhere to go when the placement has no blueprint and no resref either, which is
  what a thing must have to be defined by; nothing, today.
  Then what it read out of the module's scripts (§3), which is the part an author has to be able to
  check rather than trust: the flags a conversation's script sets, written as a `SetFlag` action
  (one, `WeMet` = 1), the people a conversation's own script takes away, written as a `MovePerson`
  action and named with the script that says so (two, the injured animal at its conversation's end
  and Stephano on the reply that sends him back to the ship), the one departure no conversation asks
  for — this tool's own reading of the module's unwired escape scripts, written the same way and
  named apart from the engine's so a reader can tell which is which (Caliban) — and the ten scripts
  whose meaning it read (`meetdog`, `metdog`, `rundoggy`, `p1f4steph_exit`, and §8's six). Four of
  the ten are named a second time, because each reads as a different thing than it looks like: the
  person a conversation's own script kills — the injured animal, whose kill script is written as a
  `KillPerson` action rather than the departure the other three endings carry (§8) — the endings
  whose own departure script was left unwritten because that death answers the same space instead,
  the hit points a conversation's own script takes off the player (one, on Sebastian's reply), and
  the scripts whose effect was something a player watched rather than anything the document holds
  (§8's four, each written as a line in the space between the reply and where it leads). Then what
  it read out of the module's own tables, which is not scripts at all: the fights the module's
  faction table says it means a player to have (one, Prospero, the only placed creature whose
  faction chain reaches `Hostile`, §8), the fight numbers written onto a creature definition for
  each of those (one today), and the creatures two areas placed with different numbers, where the
  first placement is the one kept and both are named so the author can see the disagreement —
  nothing, today. And then the two kinds of reading it could not make, named so that nothing is
  silently missing: the **openings** the original lists below one that asks nothing, which the
  engine never reads and the document does not offer — one today, on the conversation no one
  carries — and the **6 scripts on a conversation** it had no reading for at all, so nothing they
  did is in the document.
  `python3 Phase2/Tools/nwn_to_module.py Phase1/P1_Ilmatar_Masterv5c_DKM_updates.mod Phase2/MVP/Game/bcirpg_game_mvp_2024_0831A/modules/Module_Demo_004_Tempestia.json --system BFRPG --check`
- `test_scripts/shipped_modules_test.gd` — the converted module still opens, every goto
  resolves (including one that names a space in another location), and every `ChangeLocation`
  names a place that exists.
- The schema's registry: `Phase2/Godot_Toolset/Documentation/module_schema.json` has a row per
  field, which a field may not enter an example file without.

## 8. Four moments the source staged

Four moments of Phase 1's Tempest are neither a line of dialogue nor a way on, and none of them came
through the conversion at first: a fight a player could lose, a blow the player takes in the middle
of a conversation, a death, and a piece of business two people performed while the player watched.
Each was a script, a faction or an encounter — none of which a document carries. Each is now read as
far as a document holds it, and none of them needed a new kind of record: a fight rides on a person's
definition (§2's creatures section, which had held nothing a fight reads), a wound and a death on two
actions beside `SetFlag` and `MovePerson` (§2's bullet on what changes the play-through), and the
fourth on a space with a line in it. What 0 of those hit points means once the spending exists is the
game's own answer and not the source's, and it is the last section here.

**A fight, and the numbers it is fought with.** Every opponent in this game used to be built by
`rules.make_default_npc()` — the demo opponent's numbers, whatever name the space passed — so a
module could place a boss and the fight would be with a stock bandit. A person's definition may now
say what they are worth, and one in this module does:

```json
{ "id": "nw_commale",
  "fight": { "caps": { "ST": 65, "CO": 65, "RE": 95, "ME": 95, "IN": 65, "EM": 65, "AG": 65,
                       "MD": 65, "QU": 65, "CH": 65, "PR": 65, "MX": 65, "SD": 65 },
             "hp": 18, "yields_at": 1,
             "as_written": { "hit_points": 288, "challenge_rating": 48.0,
                             "abilities": { "Str": 15, "Dex": 15, "Con": 15, "Int": 20,
                                            "Wis": 15, "Cha": 15 } } },
  "name": { "default": "a commoner" } }
```

- **`caps` are the play's percentiles, restated from the source's six abilities.** The play's bridge
  runs one way — a percentile capability read as a d20 modifier (`ConflictManagerD20
  .percentile_to_d20_mod`, `FUNC_1` then `(score - 10) / 2`) — and the number written here is that
  chain inverted, `45 + 10 × the modifier`, so the game reads back the modifier the source wrote:
  Strength 15 is its +2 and 65 is the percentile that reads as +2, Intelligence 20 is +5 and 95. One
  source ability becomes one play capability rather than the average of a group, because the play
  reads each capability's own percentile: the thirteen values come from the six through
  `D20_Converter.ability_match` read backwards (ST from STR; RE and ME from INT; IN and EM from WIS;
  AG, MD and QU from DEX; CO from CON; CH, PR, MX and SD from CHA).
- **`hp` is the play's, and the one number no bridge can derive.** The source's 288 is a whole
  party's fight, and this game's sheet is worth about forty, so the hit points are the converter's
  own table (`FIGHTS` in `nwn_to_module.py`, keyed by the source's resref and carrying the reason,
  as `NAMES` and `CONVERSATION_SCRIPTS` do): 18 for Prospero, which is a boss — half again the demo
  opponent's twelve, some sixteen exchanges at these numbers, and a fight a player can lose. A
  hostile creature the table has no entry for is named in the run and given no `fight` block, rather
  than being handed guessed numbers.
- **`as_written` is the source's own numbers**, kept beside the play's because the restatement is
  the tool's: hit points, challenge rating, and the abilities as the module wrote them (`Str`, not
  `ST`). The game reads neither it nor anything else it does not know, and the reader does not check
  its shape — it is there for a reader comparing the two files, the way the run's own output is.
- **Which person a fight is with** is the action's first parameter, read as a person the module
  placed (the tag, as a condition and a move name them) rather than as a bare name: found, and the
  fight is theirs; not found — a name nobody in this module is, which is what the demo's own
  `["Bandit"]` spaces pass — and the session builds the demo opponent from the string exactly as it
  always did, so a module that says nothing about a person still has a fight (`Game._opponent_for`,
  `ConflictSession.start`'s third argument). The person is looked for wherever the module put them
  rather than in the starting space, because a fight happens on a space of its own. What the fight
  calls them is the placement's name, else the definition's, else the parameter — the same answer the
  room's own line uses (`ModuleText.person_name`, which is public for that reason): one place decides
  what a person is called.

**Whose fight it is: the module's own faction table.** The offer is not a list anybody typed. The
module's `.fac` resource says faction 1 is `Hostile` in its `Repute` table, and exactly one creature
an area places is in a faction whose chain reaches it — Prospero, faction 10, a child of 1; every
other placement here is in a friendly faction. So the converter offers a fight where such a person
stands: an option on the space they are in that `requires` them (`Attack Prospero`, beside
`Talk to Prospero`), leading to a space of its own in that location that starts the fight and returns
to the room — the module's own shape for a thing that happens in a place, with no new mechanism. The
run names the person it read the offer for, so the reading is checkable.

**A fight that ends in a surrender.** `yields_at` is where the person gives up: at or below that many
hit points left, the fight ends with "*Prospero has had enough and gives up the fight.*" instead of
"*is defeated*", and the check is made before the 0-hit-point one so a person who gives up at their
last hit point is never reported as beaten (`ExtendedConflict._check_end`). The source's own beat is
`p1_b12_final_tn`, and it is worth reading as the engine read it: the author wrote
`if (iCurrentHP <= (iMaxHP <10))` — a comparison where a division was plainly meant — and in NWN that
expression is `iCurrentHP <= 0` for any creature with more than ten hit points, so as the engine ran
it the boss surrendered only at the moment he would have died, and the tenth the author meant to
write is a tenth of the way from the end. The module's own `FinalBossFix.erf` ships the same script,
so there is no version of it that means anything else. What the document takes is the intent — he
gives up rather than dying — and says it as a number the game can act on: at one hit point left. The
fight stays an **extended** conflict, and that is not incidental: a simple conflict is one exchange,
so it could never reach an opponent's limit, and the number belongs to the fight that can. What he
does after giving up is unmodelled: the source's `SurrenderToEnemies()` is a faction state a document
has none of, so the fight simply ends and he is where he was — and nothing is marked of the surrender
itself (the source set no flag either), so drawing on him again begins the fight anew. What no longer
begins anew is **his wound**: decided with the player on 2026-12-30, a fight leaves its number on the
other side the way it leaves one on the character, kept with the person in a block beside
`character_state` — so fleeing and coming back, or saving and restoring, finds him as he was left
rather than whole (`SaveSchema.md` q2). That is decided and **not built**, so today drawing on him
again does start him fresh, as re-entering any conflict space does.

**And the arena nobody can leave.** The room Prospero is fought in — the source's `b12_final_boss`,
announced by the game on arrival under its own name, `B12_Final_Boss`, and titled **"Prospero's
abode"** in this document — has **no way out of it** in the original. ccady walked it on 2026-12-26,
came in through the great hall's corner door, and could not get back out; the data says why. It is a
separate area from the hall, not a room of it, and the way in is one-way: the hall's `doorToProspero`
at (10, 35), an `x2_door_tib_01`, states `LinkedToFlags` 2 and names the *waypoint* `WP_B12_stay` at
(40.2, 34.2) rather than a door, so the engine puts the player beside the waypoint and there is no
door on the far side to walk back through. The area then holds no second door, no placeable and one
creature, and its only other transition is the stock `newtransition` trigger `B12_stay` at
(36.6, 35.6) — which is exactly where the player lands — whose `LinkedTo` is empty and which carries
no scripts, as does the stock blueprint it was copied from. Nor does a script move anybody: the module
ships its own scripts' source, and the two the author wrote for this fight are
`p1_b12_final_ft` = `BeginConversation("p1_b12_final_ft")` and `p1_b12_final_tn` =
`SurrenderToEnemies()` and nothing else. The way out was placed and never wired, the same unfinished
joint the `castleKey`'s chain has, so a player who saved in that room in the original had nothing to
walk to and no way back to the hall they came from.
The document offers the way back the player came in by — `Leave`, on Prospero's abode, to the Great
Hall — and the run names it as the converter's link rather than the module's (`nwn_to_module.py`,
`no_way_out`, reported as "Prospero's abode -> The Great Hall"). This is the one place the recreation
is deliberately kinder than the original: a document runs no scripts, so the author's own script is
not here to move a player, and one who could not leave would be stuck in a save.

**A wound a room's own words deal.** Sebastian's camp has a space whose text is "You tense up and get
ready for the blow…", and the script behind that line, `p1d10seb_hit`, is
`EffectDamage(1, DAMAGE_TYPE_BLUDGEONING)` on `GetPCSpeaker()`. A document carries the number and not
the type — a wound here is one kind of thing, the damage types being the source's — so the space
carries `DamagePlayer ["1"]`, and the words a player reads the wound on are the module's own, which
is why the action stands where `SetFlag` does rather than having a text of its own.
`Game._spend_hit_points()` is the one place that writes it: clamped at 0, which is where death
begins (the section below), and with the sheet box drawn in the same breath, because a room is not a
conflict turn and nothing else would redraw it. The number is the play-through's rather than the
character's — the save's `character_state` (`SaveSchema.md`), so a character beaten in one
play-through arrives at the next one whole (`CharacterSchema.md` q10) — and a fight and a room's own
words now spend the same number through the same function.

**Dead, not gone.** The dog's kill ending ran `deaddog_f7` — a death applied to the animal itself —
while the conversation's end script, `rundoggy`, walks it off however the dialogue closes, so all four
of the conversation's endings said `MovePerson` and a kill read exactly like a walk-off. `deaddog_f7`
is on one reply, so one of the four spaces now carries `KillPerson ["p1_F7_injured_animal"]` and the
other three keep the departure their conversation's own end script asks for. What a death adds is how
the person went: `{person, to: [], dead: true}` in `people_moved` — the one list of who is gone, so
the replay stays one mechanism — and `Game._replay_moves()` sends a `dead` record through the same
`_kill_person` the action runs, so a save can tell a dead animal from one that trotted off, and a
reload puts the death back rather than a plain departure (`SaveSchema.md`).

Nothing in the room's words changes: the author's line after either ending stays as the source wrote
it, and what the play gains is that it knows which of the two happened. Two smaller decisions are in
it. A death outranks the conversation's own ending where the two fall on one space — the ending's
`MovePerson` is what the death answers, and the run names the ending whose departure script went
unwritten for that reason, so nothing is silently dropped. And `_kill_person` warns and records
nothing for a person the module does not place, the way `_move_person` does. `MovePerson` itself is
unchanged, and a module that says nothing about death still has departures.

**Dead: the play-through's own state, and nothing more.** With the wound and the fight both spending
the play-through's hit points, the game had to say what 0 of them means, and it says it in the room
the character fell in. `Game.character_is_dead()` is the whole of the reading — `character_state.hp`
present and at 0 or less, on a character whose own sheet carries hit points to have spent (the third
of the three below) — and there is nothing else to it: no flag, no "you are dead" space, and no
field written for it, because the save already carries the number (`SaveSchema.md`, `character_state`)
and a dead play-through is one whose save says 0. That is deliberate, and it is what a game with more
than one player needs: another character may bring the play back, and a revival has to be the same
statement read the other way — the number above 0 again — rather than a way out of a place the game
put the player in.

What a player sees, in the room they fell in:

- **the room's own words, then the game's line.** `show_space()` — the one place a space reaches the
  screen — appends `Game.DEAD_LINE`, *"You are dead."*, after everything the space says. The module
  never says it and has no words for it, so like the `[Combat]` lines it is the game's own, and it
  comes last because the room's own "Ways on: …" is still what the room states and the game's last
  word is the state the play is in.
- **everything the room offers, and none of it to be done.** Each option is drawn disabled, with
  `Game.DEAD_HINT` on it as a tooltip — the treatment the header already gives its unbuilt `Chat`
  button. Nothing comes off the screen: a player reads what the room is for and what being dead costs
  them. The box beside the play states the wound itself, `Health: 0/50`, and gains no word of its own
  for it (decided with the player, 2026-12-23).
- **the space they are in, and nothing run on arrival.** `change_node()` renders the arriving space
  instead of running its action, so a dead character sets no flag, wounds and kills nobody, rolls
  nothing and starts no fight. That is not only tidiness: a fight space whose own option returns the
  play to itself would otherwise be refused by `find_start_problem`, answered with an error screen,
  arrived at again, and refused again, for as long as anything was pressed. Loading is not affected —
  `load_game_save()` resolves the place itself and calls `show_space()` directly — so a dead
  play-through resumes in the space its save records.
- **the game's own menu.** With every option disabled, Godot's Tab traversal has nothing in the
  options area to start from, so `focus_first_option()` falls forward to the header's first live
  button (`_first_header_button`), and Tab and Enter still reach Save, History, Settings and Menu.
  Two-key playability is a rule of this game, not a convenience (the project's BCI players), and a
  dead character with no keyboard path would be a dead end rather than a state.

The disabling is said **over the room and not over every option the game makes**, and that placement
is load-bearing: a conflict's own screens build their buttons through the same `Game.create_option()`
(`ConflictSession._show()`), and one of them is the Continue on *"[Combat] You are defeated."* — the
one way out of the fight that just killed the player. It happens in `show_space()` after the room's
own options and its things are on screen, and nowhere earlier.

Three things this deliberately is not. **0 is dead, not unconscious** — nothing here stages a
character who is merely out for a while. **Nothing regenerates** — no rule brings hit points back, so
a revival today is a hand-edited save or a test setting the number (q9, q10 of `CharacterSchema.md`);
what the game does promise is the other half: a character at 1 hit point or more plays on as though
nothing had happened, which is all "functioning again" means here. And **a character whose own sheet
states no hit points is not dead**: they have none to have spent, the box reads `Health: 0/0` for them
— a hand-written character, or a test's probe — and the game does not state a death over a Health row
the sheet never had. A fight with them is refused exactly as before.

Two numbers had to agree for this to be readable at all: `PcConflictStats.take_damage()` now clamps at
0 the way `Game._spend_hit_points()` does. Before that, the last blow of a fight wrote `-1` — the
sheet read `Health: -1/50` and the refusal read "has -1 hit points" — while the same wound dealt by a
room's words stopped at 0. Actions a dead character *may* take ("Pray", "Wait") are wanted later and
are not here; the single line in `show_space()` that disables the room's options is where such an
action would be spared, and `test_scripts/death_test.gd` is what holds all of the above — the line,
the disabling, the tooltip, the header, the dead arrival, the pending flag, the 0 that is not −1, the
revival, and the save a dead play-through writes and reads back.

**A blow, as something to see.** The kelp shore is the one place the source staged something and
never wrote it down. Eleven of its conversation's replies run one of four scripts: `p1i3s_s_punch_t`
turns the sailor on Trinculo and hits him, and the other three walk the sailor, or Trinculo himself,
to `WP_locI3toI4v2` — the sailor hitting Trinculo first on the one of them that also punches
(`p1i3s_s_pnch_wlk`), and on none of the rest. The module kept the words of every entry and nothing
of what happened between them, so a player read the reply and then nothing happened.

What a player watched is what is written: four lines, one per script, in this tool's words and
nobody else's — the run lists them apart from the scripts whose meaning it read, and the module's own
`_notes` say so beside the line about synthesised area prose — and each reply that runs one leads to
a space of its own holding that line and a single `[Continue]`, which leads on to wherever the reply
led before. And where the walk left the walker is written beside the line, because that waypoint is
not a spot on the shore to stand at but the crossing itself: it stands inside the standard
area-transition trigger `locI3toI4v2`, so the space carries a `MovePerson` to The beach as well as
its words and the person is gone from the shore afterwards (§6, where which crossing it is, and why
it is the beach, is argued). The walk itself is a long one — Trinculo stands at (36.6, 37.0) and the
sailor at (38.5, 37.4) on a shore 160 m across, and the waypoint is at (158.6, 61.8), so each of them
crosses something like a hundred and twenty metres of water's edge before the engine takes them —
and it is one room over here: the distance is the part that does not survive, and the leaving is the
part that does.

One of the four lines is a way for the player as well. The reply that sends Trinculo off says they go
along with him, so the space that says he sets off carries, on its own `[Continue]`, the name of the
room he is sent to: taking it ends the talk and the play arrives at The beach, travelling between
locations the way any cross-location choice does (§6). It is the one reply in the module whose way on
leaves its own talk, and the run names it under `walks_the_play_goes_with`.

**What is not read: the blow between two people.** Two of those four scripts run
`ActionAttack(oTrinculo)` — the one attack in this module between two people neither of whom is the
player — and the document has no fight between two occupants, so what the four spaces carry is the
words and the move and not the fight. Nothing depends on it: Trinculo is not the player, no script in
the module reads the outcome, and the sailor's own `SurrenderToEnemies()` as he throws the punch has
no reader either. An NPC fighting an NPC is the shape that would have to exist to carry it, and it is
not asked for here (§4 q7 is about a person arriving, and a fight between two people already in a
room has no question of its own yet).

**And what the table reads, as it stands.** The table §3 describes now holds twenty script names:
four that change the play-through (`meetdog`, `metdog`, `rundoggy`, `p1f4steph_exit`), one death
(`deaddog_f7`), one wound (`p1d10seb_hit`), four that stage something (`p1i3s_s_punch_t`,
`p1i3s_s_pnch_wlk`, `p1i3s_s_wlk_away`, `p1i3s_t_wlk_away`, the last three of which move somebody
off the shore as well, §6), Sebastian's three (§3) — the script
that marks the first talk as had, and the two guards on his other openings, which is what let his
conversation be read at all — and seven more (§3): the second meetings' three guards (`alanso1`,
`sc_katana_add01`, `p1i3s_trnc2`) and the three lines that set what they ask (`alanso2`,
`at_katana_add01`, `p1i3s_trnc1`), and `sc_001`, the same guard again on the conversation nobody
carries. Six scripts on a conversation still have no reading at all (§3). The run names every group — the meanings it read, the person it killed, the hit points it took
off the player, the endings whose departure script it left unwritten because a death answers them,
and the lines it wrote of its own — and still lists what it could not read, so a gap in the document
is visible in the run rather than silent.

## 9. What the play carries

A definition is the module's; what a character *has* is the play's. That was true of the flags and the
hit points before it was true of items (§4 q1), and "items stored with a character as part of their
inventory" lands the same way: the list the game reads **is** the list the character document carries,
so the character-in-the-game's inventory is the character's, and what a play adds to that list is kept
in the save rather than written into the file. Four things were missing — the module's provisions
becoming instances, a list to move them between, verbs for them, and a fight that reads what is worn —
and `ItemSchemas.md` §12 is the same answer from the format's side.

- **A provision becomes an instance when a game begins.** `Game._materialise_provisions()`, called
  once from `begin_new_game`, walks every space of the module it loaded and makes one instance per
  provision — the whole stack under `quantity`, since a stack of ten arrows is one thing and §4 q10's
  "tracks, tracks and tracks" is the same shape read aloud — and a container's own `contents` become
  instances standing in the container's instance rather than in the room. The record is
  `ItemSchemas.md` §5's instance, the shape `gamePlay/ItemInstance.gd` states and
  `CharacterDocument._validate_inventory` already checked: what the definition's `charges.max` starts
  the pool with, and no `snapshot` — a thing standing where the module put it is the module's, and it
  takes the copy of its definition with it on the day it leaves. A game **resumed** from a save never
  comes here — the save's
  `instances` is the truth for it — which is what stops a provision becoming two things, and why the
  start is `_instance_of`'s only caller.
- **What the module says about carrying a thing away is `takeable`.** A provision may carry the flag
  (`ModuleSchemas.md` §4); absent is no, and that is what keeps a module's doors, trees and stone walls
  out of an inventory. The converter writes it only for what the source held *inside* something — the
  bath chest's potions, not the chest — and it travels onto the instance, so a save remembers it and
  what is put down can be picked up again (`Game._placed_record` writes it on whatever is dropped).
- **The character's list is the document's `inventory`.** `PlayerCharacter.pc.inventory` — the field
  the character document has carried since the editor was written, and `GameSave` already wrote with
  the rest of the character block — so "that inventory becomes the inventory of the
  character-in-the-game" needed no new storage, only a way to move a thing in and out. The move is one
  pair of functions, so the two lists can never both hold an instance: `Game._take_record` lifts a
  record out of the holder it lay in, `_carried_record` moves it onto the character (its `placement`
  comes off, because the character is the container it lies in and `ItemInstance.validate` refuses the
  pair, and it gains the `id` and the copy of its definition nothing addressed it by while it lay in a
  chest), and `_placed_record` puts it down in the space the character stands in.
- **A carried thing is read by the copy it took with it.** `ItemSchemas.md` §5's Portability, filled
  in at last: the definition a record is read by is `Game._definition_of(record)` — the module's own
  record for the record's `definition_id`, with the record's `snapshot` laid over it — and every
  reader of a thing is handed the map that comes out of that (`Game._definitions_for(holder)`: the
  module's items, with the holder's own records' copies winning), so `ModuleText` and `ItemProjection`
  read one map whichever kind of thing they are looking at rather than one map for the module and none
  for the character. A thing standing where the module put it keeps no copy and reads the module
  exactly as before; a thing taken off a module carries that module's whole definition, so what it is
  — its name, its words, its uses, what it is worth in a fight — is what it was when it left, whatever
  the module says now and wherever the play has carried it since; and a thing the character wrote for
  themselves, which no module ever held, is read by its own `snapshot` with nothing under it. A
  character can therefore be handed a kit in one module and play it in the next, which is what the
  other half of the request asked for ("items that are defined within the character file that did not
  previously belong to the module").
- **A page in the room, and the two keys hold.** The room offers **Inventory** where anything is
  carried, and `Game.show_inventory()` draws it the way `show_contents()` draws a container — a line
  per carried thing through `ModuleText.what_lines`, each a button, the same `Back` — so Tab reaches it
  and Enter opens it with nothing new (`TwoKeyInterface.md`). A line opens the thing's own page: its
  description, the definition's own uses by their verb id, and the verbs the holder allows — Equip or
  Unequip where the definition carries an `equip` aspect, Drop always. **Take** is offered where the
  module says `takeable`, on the thing in the room and on each line of a container's page, so a chest
  is emptied a stack at a time; a name-only thing — a door, tracks, a tree — offers none, exactly as
  before.
- **A use does something.** `Game._use` is where "use those items to do stuff" lands. A use whose
  `resolution` is `auto` applies `effect.stats[]` + `effect.amount` — for the potion, Health, asked at
  the moment it is needed and no further than the sheet's own value, `health_max()` — and pays what it
  costs: `consumes.charges` spent from the pool the definition's `charges.max` started, the use's own
  `empty` words where the pool has not got it, and the thing gone when the pool empties. A use this
  play cannot resolve — `check`, `contested`, a `skill_gate` nobody cleared — says so rather than
  pretending, which is #128's tail; and a thing still lying in a room answers with the module's words
  and *does* nothing, because the effect is done to the character and the player has not picked it up.
- **The projection, which is how a shield changes a fight without changing a character.**
  `gamePlay/ItemProjection.gd` derives the capabilities a **worn** thing is worth and writes them
  nowhere: a `weapon` aspect becomes one carrying `attack` (the character supplies its `score`, from
  the definition's `skill_gate.skill`; `weapon.damage_modifier` is its `modifier`) and an `equip`
  aspect one carrying `defend`, named `<id>_defense` — `ItemSchemas.md` §5's two rows, read by §6's
  rule for a level whose backend is not decided yet. `PcConflictStats` reads the sheet **and** the
  projections: `attack_percent()` is the character's `ST` plus what they hold, `defence_percent()`
  their `AG` plus everything carrying `defend`, and `ExtendedConflict` rolls those two where it always
  rolled the raw values. An item changes whether you are hit, not how hard — the damage scale is #122.
  Neither number is ever written into `player_capabilities`, and that is the point rather than a
  preference: `set_defense()` sums into a capability a save persists, so a shield's bonus that reached
  the sheet would be written into the character by the next save and would outlive the shield.
- **The save keeps the changed character; the file does not learn about it.** `GameSave` needed no
  change: its `instances` holds the world's placements and the character block holds the sheet and the
  inventory, so a load brings back what was taken, what is worn and what was spent — the "export the
  updated character" half of the request as far as the save goes. Writing the changed character back
  into its own file is the other half of #126 and is not here: `CharacterSchema.md`'s "the file is the
  character; a play borrows it" stands, with the one-writer rule that document already states.

**What Tempestia gained.** One word, and it is the converter's own rule rather than an author's
addition: a **potion is drunk** (`nwn_to_module.py`, `VERBS_BY_KIND`). A thing the source put inside
something carries no box of its own — an item in a chest is a resref and four words, and the `.uti` it
names is in NWN's data files — so nothing in the source offers a potion a verb, and a potion a player
could look at and not drink would be a misreading of a kind the source names plainly in its resref
(`nw_it_mpotion*`, the same series `NAMES` reads "a potion"). The use is the thing's last
(`consumes: true`), and what it does is the source's own: the potion's whole magic is one
`Cast Spell` item property (property 15), whose subtype names the spell, and the converter reads
it into the use's `effect` with the amount in the play's percentile units — the three healing
potions carry Health at 10, 19 and 100 points (Cure Light Wounds, Cure Moderate Wounds, Heal;
`nwn_to_module.py`, `HEALING_BY_SPELL`, `ItemSchemas.md` §11 q28). Each potion also says what
drinking it feels like when the use comes off — `You feel healthier.`, `You feel much better.`
or `You feel whole again.` — in the converter's own words, because the source states none: its
impact scripts play the base game's line and no more (`SAID_BY_SPELL`, `ItemSchemas.md` §11 q30).
The message is said on use only. What a potion is stays its look: the converter writes each one a
line about the bottle and never its effect (`LOOK_BY_SPELL` — a cloudy green draught, a clear
blue one, a golden one warm to the touch, a foaming mug of dark ale), so a player learns what a
potion does by drinking it. The name is the source's `a potion` for all four. The fourth potion
is a beer, whose effect lowers Intelligence for a while. The play keeps `IN` — one of its
thirteen capabilities — but applies no effect but Health
(`Game._apply_use`), and measures no time at all, so even an applied decrease would have no
moment to be undone: nothing today knows how or when to restore it (`ItemSchemas.md` §11 q29).
So the beer is drunk, says `You feel woozy.`, and nothing changes but the bottle being gone.
 Everything else the request's items need
is the source's own, and the form that writes a potion's use is the toolset's: `uses` were authorable
before this work, with the charges a use spends drawn on the card beside the verb, and the card now
draws the other form of a cost as well — the box that spends the item itself
(`Main/screens/wizards/item_creation/use_card.gd`, `ItemSchemas.md` §8).

**What the tool proves with is its own.** The shields the fight numbers are proved with are not in
Tempestia and must not be: the source ships no shield, the converter writes only the container and
plot aspects it can read, and a thing the tool added to a converted module would be dropped by the
next run of the converter. So a shield lives in test data, and there are two kinds of that. The
checked-in module `modules/Module_Demo_003_Loc.json` carries one — a `small_shield` definition with
a `weapon.damage_modifier`, an `equip` aspect and the `defense` level beside it, lying on the shore
as the module's one thing marked `takeable`, so a person can start a play there, take it and wear
it. And `test_scripts/inventory_test.gd`, which writes its own module rather than reading one,
holds a second, with the same three numbers: that one is what the checks read the two tallies of
(§6 above).

**What is not here.** Nothing *removes* an item: the verb that takes one away is unwritten, and a space
that does is §4 q7's door (the same arrival mechanism a person would use). `GiveThing` is the other
direction and is implemented (§11): a room's words hand the play a thing, which is how the key the
source's `figure2` describes but never gives became reachable.
Splitting a stack, containers inside a carried container, weight and capacity are all unread, and one
thing to a slot is undecided (`ItemSchemas.md` §11 q24), so two rings are both worn on the fingers.
The damage and defence scales are #122, which is why `weapon.damage` is not read at all and the two
numbers that are read are backends an author entered by hand or left null.

## 10. A talk is a stretch of spaces

A conversation is a **record** in the module document now — its resref, its entries, and each entry's
replies (`ModuleSchemas.md` §3) — rather than a run of spaces a dialogue's entries were spread across.
The engine still plays a space at a time, so the loader expands a conversation's entries into the
spaces of the **location that offers it**, and everything downstream is unchanged: a reply is an
option, an entry is where the player is, and `change_node` is how they move. What is new is only what
the record adds on top of that: the loader tags each expanded entry with the conversation it belongs to
and the space that offered it (`Locale.conversation`, `Locale.talk_home`), and the game keeps one
piece of state a space graph did not need.

- **Entering a talk remembers where it was entered from.** `Game.talk_origin` is the `Locale` the
  player was standing in when the talk began. `change_node` sets it on arriving at an entry from a
  space that is not of that conversation, and leaves it alone while the player moves between the
  entries of one talk — the first entry is the way in, every later one is inside. Arriving anywhere
  that is not an entry clears it, which is what makes "in a talk" exactly "`talk_origin != null`".
  The recording is in `change_node` and not in `show_space`, because a save restoring an entry renders
  the space without entering anything: the restore puts the origin back itself.
- **A reply that leads nowhere ends the talk, back where it began.** In the document that reply has no
  `goto`; the loader gives it `ModuleDocument.LEAVE_TALK_TOKEN` as its destination, an id no module
  writes, so it can never be mistaken for a space. `_on_option_pressed` reads the token where it reads
  the game's other tokens and `_leave_talk` renders the remembered room with `show_space` — the
  render-only path, so the room's own action does not run again and its choices are not offered
  afresh. A talk whose origin is not known — a save written before the game kept one — falls back to
  `talk_home`, the space that offers the conversation, which the loader put on every entry; an entry
  with neither stays where it is rather than trapping the player with a reply that does nothing.
- **A relocation ends any talk.** A choice whose `goto` names a space in another location is the way
  between locations, and a `ChangeLocation` standing on a room does the same thing in an older
  document; either way the player is in another location afterwards, where the room a talk was entered
  from is not a place to return to: a crossing clears `talk_origin` in `change_node`, and `_relocate_to`
  clears it for `ChangeLocation`.
- **A save inside a talk says where the talk was entered from.** `GameSave`'s `place` may carry
  `talk: {region, location, space}` — the same three names `place` uses, written only when a talk is on
  (`Game.get_save_state`) and checked the same way (`GameSave._validate_place`). A save taken in a room
  carries none, and so does one written before the field existed, so the block is optional in both
  directions. `load_game_save` restores it through `findRelocationLocation`, the function every other
  place is found by: the player resumes inside the entry they saved in, with the same room to leave to.
  A room the module has dropped since the save was written leaves no origin, and the play falls back to
  `talk_home` as it does for an old save.

- **A reply may carry a guard of its own, and a link's guard is read on every link.** The original
  hangs an `Active` script on a *link* — which reply an entry offers, and which entry a reply leads to
  — and the converter reads it on all of them, not only on the starting list, through the same
  `CONVERSATION_SCRIPTS` table the openings are read with. An entry's link guards the reply from that
  entry; a reply's link guards that particular way out. A guard the table has no reading for leaves the
  reply **unguarded** and is named in the run (`guards_not_read`), because an option that cannot ask is
  better than a player line that has gone missing — which is what `calibanf6pathing` is, a script the
  author never finished. What the guard comes to in the document is an option's `requires`, so the
  reply is offered only where its own state holds. The author guarded five links this way —
  `b11convokingal` and `fixed_alanso`, each with `if(!HasItem(GetPCSpeaker(), "b11PlotJournal"))
  return FALSE;` — and they come to four options, because one of the five guards the way out of a reply
  the entry's own link already guards. Each of the four is offered only while the play is carrying the
  Odd Journal (`carries`, §11).

**What is not here.** The origin is one room, not a stack: a conversation cannot open another one
mid-talk, and one room of origin is what keeps it that way (`talk_origin` is a single room, set when
a talk is entered from a space that is not of it). Where a conversation is offered from a person,
the condition on the option is the person
(§4 q1), which is unchanged: the talk is still guarded by who is in the room, what the play-through
has marked, and what it carries. A conversation card on the Space Map, and the toolset's editing of a
reply's `requires`, are the toolset's side of this and are described in its own documentation.

## 11. What a room does as you arrive

A space has always run one action on every arrival, and a choice has always carried a condition
(`options[].requires`, §2). Those two facts are now one: a space's arrival is a **list** of
`{action, action_params, requires?}` — `actions` — and each element runs only where the condition it
carries holds. That is an area's `OnEnter` script in the document's own vocabulary, and it is the
answer to §4 q7. Nothing new was invented to get there: the verbs, the flag store and the tests were
all here, and the work was letting the list be a list and the condition be shared.

**What happens, in order.** `change_node` is the one way into a space — a choice, an action, a fight
ending — and `show_space` is the render-only path (a talk ending, a save being restored). Arriving:

1. the destination is found across the module; a crossing to another location rebuilds that
   location's spaces and clears `talk_origin`, and arriving at an entry from elsewhere in the room
   sets `talk_origin` to the room being left;
2. `current_space` becomes the destination;
3. a **dead** character is shown the space and nothing runs — no flag, no move, no wound, no roll, no
   fight (the way back from a fight the player died in comes through here);
4. **the space's own actions run**, in the order the module states them, each skipped where its
   `requires` does not hold. `was_visited` is read from the space **before** anything runs, because
   showing the room is what sets the mark: the first arrival sees `false`, every later one `true`;
5. the walk **stops at the first action that takes the screen** — a `ChangeLocation`, an ability
   check, a die roll, a `StartConversation` — because an action that drew its own screen has said
   what the arrival is, and one after it would be said over the top of it. A fight goes further and
   owns the play outright;
6. `show_space` renders the room where the actions left the screen to it: the mark set, the words
   composed (the room's text, then who is here, then what is here, then what was said as the play
   walked in — and where the room's own text ends with its "Ways on: …" line, the built lines go
   **before** it, so the ways on stay the last thing the room says), the choices
   each offered only where its own `requires` holds, the Inventory page where anything is carried,
   and an autosave.

**The three triggers are conditions, not names.** Nothing asked is every arrival; `{visited: false}`
is the first; `{visited: true}` is every one after it. `visited` is a test a condition may ask, read
by the same `_requires_holds` a choice's `requires` is read by, so a choice and an action cannot come
to disagree about what the document means (§4 q8). It is deliberately not a flag: the ambush happens
once because it happened once, not because the ambush's own entry set something. An author who wants
more than that has the same tests a choice has — `occupant`, `carries`, `flag` with `is`, `flags` — so
"on enter once he is here" and "on enter in a play-through's state" are written, not named.

**`carries`, which is the other way about.** Every other test asks about the room; this one asks what
the **play** has in hand, which is what a converted script asking `HasItem` comes to
(`b11journalscript`'s `if(!HasItem(GetPCSpeaker(), "b11PlotJournal")) return FALSE;`). It names an item
definition the module holds and is answered out of the character's own inventory by the same two
readers everything else finds a carried thing by, so a thing the play is carrying is one wherever it is
looked for — taken off a floor, taken out of a chest, or handed over by `GiveThing` — and a condition
is answered the same way whether the thing was come by or given. The document checks that the id names
a definition the module holds, so a typo is refused where the module is read rather than at play. It is
one test and not two: a thing a player carries is not also a thing in the room, and a module that wants
both asks both.

**A game opens by arriving in the start space** — the same `change_node` every later arrival is — so
the space a module marks `start` runs its own list as the play begins, which is how the converted
module's ship greets the player with Trinculo's line. The arrival is the ordinary one in every respect:
the list runs in order, each action under its own condition, and the room is shown where the actions
leave the screen to it. **A load is the one that does not arrive**: `load_game_save` renders the space
the save was taken in (`show_space`, not `change_node`), because the play-through's state is the
save's and re-running the room's list would set a flag a second time or bring somebody in twice.

**Four verbs bring something about rather than state something.** The rest of the vocabulary says what
is true (`ShowText`, `SetFlag`, `MovePerson`, `KillPerson`, `DamagePlayer`, the checks and the
fights); these four make something happen. The first two act on the room — somebody is standing in it,
a talk has begun — and the last two act on the play: it hears a line, and it comes to carry a thing.

- **`SpawnPerson ["<tag>", "<blueprint>"]`** — a person the module holds a blueprint for and has
  placed nowhere stands in this space, with the name and the conversation
  `creatures.creature_definitions` give that blueprint. It does **nothing** where they already stand
  somewhere in the module: a person who is here is here, which is what stops a second walk-in
  duplicating them and keeps somebody a script moved away moved. The arrival is recorded in
  `people_moved` in the same shape a move writes, so a save taken in the room brings them back on
  load.
- **`StartConversation ["<conversation>", "<entry>"]`** — the room says its own words first (which is
  also what marks it seen), and then the talk begins at that entry, exactly as pressing a "Talk to …"
  choice does: `talk_origin` is the room, so leaving the talk returns there, and History reads in the
  right order — you walked in, then he came at you. It takes the screen, so the room is not rendered
  a second time.
- **`Speak ["<tag>", "<line>"]`** — somebody in the room says the line, and the room's own words end
  with it. It is an **event and not a state**, which is why it is an action rather than a field on the
  occupant: the source's mechanism is `ActionSpeakString` on a creature's `OnNotice`, which fires every
  time they notice the player, so it can be guarded, ordered among the other arrival actions, and said
  by somebody who is not an occupant at all. The line is recorded on the arrival and read out by
  `ModuleText.said_lines` after what is here and what can be seen — a line somebody speaks as the play
  walks in is the last thing to have happened, and the room reads in the order it happened. It is said
  **once per arrival**: the record is emptied as the arrival is drawn, so a room rendered again without
  being walked into — a talk ending, a save restored, a thing's page closing — does not say it a
  second time. The name is resolved when the line is spoken rather than when the room is drawn, so a
  line stays attributed to whoever said it even after a later action moves them out; and a person the
  room keeps unseen is named here all the same (§2's `hidden`), because what was said was said.
- **`GiveThing ["<item id>"]`** — the play comes to carry a thing definition the module holds. It is
  the one action whose effect is on the character rather than on the room, and the record is made the
  same way a thing taken off a floor is made (`Game._carried_record`), so what a save writes and what a
  `carries` condition asks after do not depend on how the thing was come by. A thing the character
  already has is given again, because two of a thing is two records — which is what two of a thing
  taken off a floor is too. What it is *for* is the joint the source never closed: the author's
  `figure2` says "you dig around in the mud and pull out a key" and ships no script behind it, so the
  key that opens `dinnerChest` is given by the words and by nothing else (§2, and the run says so).

**A use may ask before it happens.** `uses[].requires` is the same condition, read by the same
`_requires_holds`, checked at the top of `Game.show_verb` before the verb is answered at all — so a
chest the module gated says so whichever verb is pressed on it and a container it cannot be opened is
not opened into either. The verb is still **offered** where the condition fails: a locked chest a
player is told about is better play than a chest with no way to touch it, and it is what the original's
engine said. What the game answers with is its own line, built the way every other refusal is
(`"You cannot %s %s."`), and not the module's — a module's own words for the refusal would be a new
field on a use, and is not here. The converter writes one where the source states a lock as **data**
rather than as bytecode: a placeable with `Locked = 1` and a `KeyName` gets
`{"id": "open", "requires": {"carries": "<the key's own id>"}}`, which is `dinnerChest` and its
`castleKey` — the author's `b11chestscript` is on `OnUserDefined`, which never fires, and the lock is
stated on the placement.

**The camp, which is what the work was for.** Sebastian's ambush was an area `OnEnter` script in the
source: he arrives and comes at the player. One action could not say it — a spawn *and* an opening —
and nothing could say "once", so the room stood him in it from the start and offered "Talk to
Sebastian" before he had ever spoken. The converter now writes no occupant for him and states:

```json
"actions": [
  { "action": "SpawnPerson", "action_params": ["p1D10Sebastian", "p1d10sebastian"] },
  { "action": "StartConversation",
    "action_params": ["p1d10seb_dialog1", "e00"],
    "requires": { "visited": false } } ]
```

The first walk-in brings him in and opens the ambush; a later one shows the room as it is, with "Talk
to Sebastian" among its choices — which the module's own flags already guard. The room's words are
composed after the actions, so no arrival ever says "Here: Sebastian." before he has come at you.

**`p1d0seb_telenpc`, and where Sebastian can be talked to.** The script does two things —
`SetLocalInt(GetPCSpeaker(), "iGoneToBoat", 1)` and `ActionJumpToLocation(GetObjectByTag(
"p1D10Sebastian"), WP_boatTeleportNPC)` — and the entry that runs it now states both, in that order:
`SetFlag`, then `MovePerson` to The beach. The move is the source's own, and `_move_person` already
erases him from the camp, so he really leaves. That makes the boat opening (`e18`) reachable only
where he then stands, so the same "Talk to Sebastian" choices the camp carries are written on The
beach too, each already guarded by `occupant` and flags. Without that the flag would be set and
nobody could act on it. The camp's own `e18` choice stays where it is: its `occupant` condition
simply fails once he has gone. The converter's table comment (`nwn_to_module.py`,
`CONVERSATION_SCRIPTS`) is corrected to match: `iGoneToBoat` is set by two scripts —
`p1d0seb_telenpc` on entry 13, which is readable, and `p1d0seb_teleport` on a *reply*, whose `sets` a
document has no place for, since an option acts nowhere.

**`a camp in the woods`.** `area001` was titled "Sebastian's camp", which the room's own first line
repeated and every choice leading there named a second time (each said "Go ... to Sebastian's camp",
the direction being whichever way the player came). `nwn_area_text.json` now
titles it **"a camp in the woods"** — one line, and it fixes both, because a location's name is what
both read. The one consequence, noted in §4 q8 rather than fixed: a save records a place by name, so
an older save's record for that location matches nothing and its `visited` mark is lost.

**Five slips of the pen mended.** `TYPOS_MENDED` (`nwn_to_module.py`) gained the four the author
never had pointed out — `shab isle` → `shabby isle` (one sentence the module says four times),
`foward` → `forward`, `enfuriated` → `infuriated`, `voilence` → `violence` — beside the one a player
had (`What do truth do you seek` → `What truth do you seek`), and the two from the report before it.
A slip written as the whole of a line is mended only where the line is nothing else, since the same
words open a line the author got right.

**What is not here.** A space's list is the only list an event reads. Triggers that fire on anything
but arrival — on leaving, on a turn passing — have the shape's place and nothing that reads them.
`StartConversation` names the entry it opens on, as a choice does; a verb that picks the opening
itself needs the starting list in the document. `GiveThing` hands a thing over and nothing takes one
away, so `RemoveItem` is still plan and a *thing* that arrives other than by being given is this same
list with a verb nobody has written (§4 q7, §9). And a use's condition is read where a choice's is,
but a use's *effect* is still the character's: a key opens a chest in the document by being asked for,
not by doing anything to the lock.
