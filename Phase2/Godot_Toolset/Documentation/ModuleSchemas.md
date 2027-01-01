# Module document schema

Design note for the one file that defines a module: its regions, what its things, its people and
its conversations are, and where both of them start. This is the umbrella the items schema became a part of —
`ItemSchemas.md` is the `items` subschema, this note is the module around it.

**Status:** proposal, not yet agreed. The game reads the document by default:
`gamePlay/ModuleDocument.gd` checks it and builds the same Locale graph the XML loader builds,
and `Game.gd`'s `runJSON_NodeBuilder()` loads it; the XML loader (`runXML_NodeBuilder()`) is
kept as the fallback for modules written in XML. The toolset writes it: the frame writes a new
module document from File > New module... or opens one from File > Open module..., and the items
wizard edits its items subsection, and an old companion items file is read as one and written
back in this shape. Two real documents exist. The first is
`Phase2/MVP/Game/bcirpg_game_mvp_2024_0831A/_userFiles/Module_Demo_003_Loc.json` (tracked),
transformed from that module's XML and verified equal to it. The second is
`Phase2/MVP/Game/bcirpg_game_mvp_2024_0831A/modules/Module_Demo_004_Tempestia.json` (tracked),
converted from a Neverwinter Nights module and the richer example: it is the one that
demonstrates provisions, occupants and conversations, so most rows of the registry are shown in it. The two
field registries sit beside this note.

Related:

- `ItemSchemas.md` — the `items` subschema: definitions, uses, aspects, genre overrides
- `item_schema.json` — that subschema's field registry, one row per field
- `module_schema.json` — this note's field registry: the document's own fields, the regions, the
  spaces, the provisions and occupants they hold, and the creatures and conversations sections
- `Phase2/MVP/Game/bcirpg_game_mvp_2024_0831A/_userFiles/Module_Demo_003_Loc.json` — the
  transformed module (the example behind `shown_in` for the tree)
- `Phase2/MVP/Game/bcirpg_game_mvp_2024_0831A/modules/Module_Demo_004_Tempestia.json` — the
  converted module (the example behind `shown_in` for provisions and occupants)
- `Phase2/MVP/Game/bcirpg_game_mvp_2024_0831A/Documentation/ScriptsAndState.md` — where
  placement came from, what the converter writes, and what the later pieces owe it
- Issue #120 — the toolset's wizards; #125 — place items in spaces and grant or remove them;
  #127 — the save owns instances; #129 — give the module definition an id

## 1. The document

One JSON file per module. Its keys are the module's own, once, at the top:

```json
{
  "version": "module-schema-draft-1",
  "module": "Module_Demo_003_Loc",
  "system": "OPEND6",
  "_notes": [ "…author notes, one per string…" ],
  "regions": [ … ],
  "items": { "item_definitions": [ … ] },
  "creatures": { "creature_definitions": [ … ] },
  "conversations": { "conversation_definitions": [ … ] },
  "flags": { "flag_definitions": [ … ] }
}
```

- `module` is derived from the file's name — `Module_Demo_003_Loc.json` is
  `Module_Demo_003_Loc` — as the items companions derived it from theirs, so the name the
  document claims and the name it is written under cannot drift apart. `#129` wants the module
  to declare an id; this is it.
- `system` is the one system every number in the module is written in, hoisted from the items
  file (§6 of `ItemSchemas.md`), which is why the items subschema does not repeat it.
- `_notes` are the module's author notes and belong to neither subschema.
- `regions` and the four definition sections — `items`, `creatures`, `conversations` and `flags` —
  are the subschemas: the world, what a thing is, what a person is, what a dialogue says, and whose
  state a flag is (§3). `regions`
  is the only one a module must have content in; a document written before the creatures or
  conversations sections existed simply carries none, as the transformed
  `Module_Demo_003_Loc.json` does, and one written before `flags` did carries no declarations,
  which leaves every flag it states the world's, as every flag reads today.

The frame's Module Tree window browses the subschemas read-only — the items by tag and
default name, the creatures the same way, the conversations by resref with their entries, the
regions down to their spaces — and opens with the module. §4's placements are browsed where they
are held: a space carries the people standing in it
and the things placed in it as rows of its own, a person's kit under the person and a container's
contents under the container. It never writes; the editors are the scenes that edit the document's
sections.

Each subschema is one section for a save, so the module toolset and the items toolset are two
writers on one document, and a save names only the section it changed — the section ownership
`ItemSchemas.md` §9 describes. Whether each subschema eventually carries its own `version`
instead of the document carrying one is open (§7).

## 2. The regions subschema

The tree, and the game's three `Locale` levels:

```
regions[ { name, description, locations[ { name, description, spaces[ { … } ] } ] } ]
```

A space is what the player is in: a node with prose and choices.

| field | meaning |
| --- | --- |
| `id` | the space's id, unique across the module, and what a goto names |
| `start` | `true` on the space whose location the module starts in; absent otherwise |
| `actions` | `[ { action, action_params, requires? } ]`: what happens as the player arrives, in order. Each element runs on every arrival unless its own `requires` says otherwise, and the walk stops at the first that takes the screen — a `ChangeLocation`, an ability check, a die roll, a `StartConversation`. A space written before this list existed states its one action as `action` with `action_params`; either spelling is read as a one-element unguarded list, and a space stating both is refused rather than guessed at |
| `text` | the prose shown, carrying `**/word**` genre flags — opaque to the schema |
| `options` | `[ { label, goto?, conversation?, entry?, requires? } ]`: the choices, in order; a choice states `goto` (a space) or `conversation` (a dialogue to start), never both |
| `provisions` | what may start here (§4); absent when nothing does |
| `occupants` | who is standing here (§4): `[ { id, creature, name?, appearance?, conversation?, hidden?, provisions? } ]`, where `id` is the tag the module placed them under; absent when nobody is |

**What an action is.** A verb and its parameters, in order, as strings: `ShowText`, `ChangeLocation`,
`AbilityCheck_Conditional`, `TestAbilityCheck`, `TestDieRollAction`, `StartSimpleConflict`,
`StartExtendedConflict`, `SetFlag`, `MovePerson`, `KillPerson`, `DamagePlayer`, `SpawnPerson`,
`StartConversation`, `Speak`, `GiveThing` (later `GrantItem`, `RemoveItem`). The last four bring
something about rather than state something: `SpawnPerson` `["<tag>", "<blueprint>"]` stands a person
the module holds a blueprint for and has placed nowhere in this space — and does nothing where they
already stand somewhere, so a second walk-in does not duplicate them — and `StartConversation`
`["<conversation>", "<entry>"]` says the room's own words and then begins the talk at that entry,
taking the screen. `Speak` `["<tag>", "<line>"]` is somebody saying the line as the player arrives,
composed into the room's words under the speaker's name — `Trinculo says, "Come talk to me!"` — which
is what the source's `ScriptOnNotice` did, and it is an action rather than a field on the occupant
because the source's own mechanism is an event and not a state: it can be guarded, ordered among the
other arrival actions, and spoken by someone who is not standing here. The line is said once per
arrival: the record is cleared by the next one, so re-rendering a room — a talk ending, a save
restored — does not say it again. `GiveThing` `["<item id>"]` is the play coming to carry a thing the
module defines, put into the inventory the way taking one up is.

**An action may ask before it runs.** `requires` on an action is the same record a choice's is, read
by the same reader, so the two cannot come to disagree about what the document means: `occupant`,
`carries`, `flag` with `is`, `flags`, and `visited`. `visited` is whether this space had already been shown
before this arrival — `false` is the first time, `true` every time after — which is how a one-time
arrival is written. The three triggers an author means are therefore conditions rather than names:
nothing asked is every arrival, `{"visited": false}` the first, `{"visited": true}` every one after
it. It is read before the arrival runs and marked after it. A game opens by *rendering* the start
space rather than arriving in it, so the start space's guarded actions never run.

A choice's `requires` is read by the same reader, and `visited` is the one test of it that a choice
cannot ask: a choice is only ever offered on a screen, and a screen is a space that has been shown, so
the answer is always `true` — `{"visited": true}` is offered and asks nothing, and
`{"visited": false}` is never offered at all. A choice has one answer only, so no document needs it
there; an arrival is where the question means something.

**Identity rules.** The engine resolves names by walking the tree, case-insensitively and
first-match-wins (`Game.gd`'s `findRelocationLocation`), so:

- a region's name is unique in the module;
- a location's name is unique within its region;
- a space's id is unique across the module, because a goto names a space without saying which
  location it is in; both readers refuse a repeated one.

A duplicate region or location name is a warning rather than a refusal, and the first in document
order wins.

**What a goto may name.** An option's `goto` is a space id anywhere in the module. A space in
another location is the way between locations: the game sets the destination location's place,
makes its spaces the ones it addresses, and renders the destination, so one choice is the whole
of the travel and no space in between is needed. `ChangeLocation` still travels too — it is the
hand-written way, and what older documents carry — and its three params are
`[region name, location name, space id]`. The converter writes no `ChangeLocation` for an area's
way out: the hub's choice names the destination hub directly.

**A rename follows every reference.** Because a space id is one name across the module, the editor's
rename rewrites every choice that states it in `goto`, wherever in the module the choice sits, and
every `ChangeLocation` parameter that names it. A conversation's id is built into its entries' ids,
so renaming one renames every entry and every reference with it: a choice's `conversation` and
`entry`, and a person's `conversation` — on an occupant and on the creature definition behind
them. A rename that would collide is refused whole rather than half written.

**A space's place is the document's, so a move is the document's business too.** A space stands in
exactly one location and no key of the record says which: the tree fixes it, so a move is two arrays
changed and the record untouched. What a move has to follow is a `ChangeLocation` and not a choice:
it names its destination a place at a time — region, then location, then space — and the game finds
the region, then the location under it, then the space *inside that location*
(`Game.findRelocationLocation`), so a space that stands elsewhere makes two of the three parameters
name a place the space is no longer in, and nothing says so: each of the three names still resolves,
because the validator asks them one at a time (so does the toolset's, `_destination_warnings`). A
move therefore re-points the landings that named the space where it stood, and leaves a landing that
named it somewhere else as the file wrote it — that one was a journey the module could not make
already. A `goto` names a space by id anywhere in the module, so the choices that lead to a moved
space need nothing (`ModuleEditor.md` §6, §8 q11).

**A choice may start a conversation instead.** An option states `conversation` (a definition in
the conversations subschema, §3) and optionally `entry` (one of that conversation's entries),
and then no `goto`: the two are alternatives, and a choice stating both is refused. A choice with
no `entry` opens the conversation's first entry. The loader expands the conversation's entries
into the spaces of the location that offers it, so a talk is played as a stretch of spaces while
the document keeps it as one record; a reply inside the talk that leads nowhere has no `goto` and
is the way out, and the game returns the player to the space the talk began in. A conversation
may therefore be offered from spaces in more than one location: each room that offers it gets its
own copy of the entries, named for the room (`<offering space id>@<resref>_<id>`), so no two
copies share a name and a talk is played where it is offered (§3).

**What a die roll's params are.** `TestDieRollAction`'s params are the dice to roll, one param
per die, each naming a die by its faces (`["4", "6"]` rolls a d4 and a d6; `["10", "10"]` is a
percentile roll, whose two d10s are read as tens and ones). A die may also be written in the
notation the character sheets use — `"D6"`, `"1D6"`, `"1D6+2"` each name a d6 — and the game
reads either form. Only the faces of a valid die type are rolled: `4`, `6`, `8`, `10`, `12` and
`20`, so a param naming anything else rolls nothing, and the toolset should warn rather than let
the roll come up short.

**`start` selects a location, not a space.** The loader displays the first space of the
location that holds a flagged space, whichever one was flagged; in the example they are the
same. The toolset should warn when they differ, and should treat more than one flagged location
as an error — the engine takes the last one it reads.

**Text is flagged prose.** Since the 2024-05 series of module edits the prose carries
`**/boat**`-style flags that the game rewrites per genre (`Game.gd`'s `flags_fix()`); a text is
therefore a string the schema never parses, in module prose as in item prose.

**A text may also name the character hearing it.** A line — or an option's label — may carry
`<FullName>`, `<FirstName>`, `<LastName>` or `<class>`, which the game fills in from the
character being played (`gamePlay/ModuleText.gd`), the way the format a converted module came
from filled them in when it built the line. An author writing one of these should know what
happens when there is nothing to put there: the character has one free-text display name, so a
name of one word answers to `<FirstName>` and `<LastName>` alike, and a character with no name,
or none to be a class, leaves the token standing in the line — a gap in the text, which the
schema does not police and the toolset need not warn about, and which reads better than a blank
the player has to guess at. A token the game has never heard of is left as written too, so a
module from another format loses nothing to the filling.

**Options are pairs.** The XML wrote `Option_Labels_001` / `Option_GoTos_001` by index, and an
older generation wrote plain repeated `Option_Labels` / `Option_GoTos`. Both are one list of
pairs here; the index pairing the XML relied on cannot shift a label onto another choice's
destination.

**A choice may ask before it is offered.** `requires` is what the play-through must have for the
choice to be there at all: `occupant`, the tag of a person who must be standing in the space;
`carries`, the id of a thing definition the module holds which the play must be carrying; and
`flag` with `is`, the number one of the module's flags must hold. All are optional — an
option stating none of them is offered always, which is every choice of a module written before the
field existed — and the two flag fields are asked together or not at all, since a flag with nothing to
compare it to would be a condition the reader has to invent an answer for. Asking several things at
once is `flags`, a list of those tests every one of which must hold: it is what a converted
conversation's openings are written as — each option states the whole of the state its opening
belongs to, so exactly one of them is offered and which one does not depend on the order the choices
are in — and a condition states `flags` or `flag` with `is`, never both, having otherwise two
spellings and no rule for which stands. A flag's *name* is the whole of it here and nothing has to
declare it; what the module may state is **whose** it is, in `flags` (§3), and a flag nothing
declares is the world's, which is what every flag in a converted module is today. A flag is set as
the play goes by a space's `SetFlag`, and one nothing has set reads as 0, so a choice asking for it
appears once the play has been somewhere that set it. A condition on a person is asked of the space
the player is in, so a person who has moved on is asked for in vain.

**What a space does when it is pressed.** `ShowText` shows the prose and nothing more, which is what
most spaces do, and `ChangeLocation` moves the player on (§ above). The four the play-through's own
state is changed by stand where `ShowText` stands, and each takes the one thing it needs to be
runnable. `SetFlag` takes `[flag, number]` and gives that flag that number, wherever the flag is
kept: one the module declares in `flags` (§3) is the state of the entity the declaration names, and
one it does not declare is the world's. `MovePerson` takes `[person]` — and the person is out of the
module, which is what the source's `EscapeArea` did — or `[person, region, location, space]`, and
they are standing there instead. `KillPerson` takes `[person]` and takes them out of the module by
dying, which is a departure a save tells apart from a move, so a person killed is dead rather than
merely gone. `DamagePlayer` takes `[number]` and spends that many of the player's hit points, which
is how the source hurt a player in the middle of a conversation. Neither of the last two needs the
module to have said anything in advance: the play-through's hit points are the save's, and death is
that number at 0 and nothing more. `StartSimpleConflict` and `StartExtendedConflict` begin a fight,
and the person fought is the one standing in the space rather than a parameter: which of the people
the module placed a player is meant to fight is read out of the source's own faction table, and
written onto that person's definition (§3, `fight`).

## 3. The definitions subschemas

The document carries four sections of definitions — `items`, what a thing is; `creatures`,
what a person is; `conversations`, what a dialogue says; and `flags`, whose state a flag is. Each
is a list of records under one
`*_definitions` key. The items and creatures records carry an `id` in the item schema's safe
alphabet, and are named by the placements in the world; a conversation's `id` is the dialogue's
resref, and a space's choice names it with an option's own `conversation` field (§2); a flag's
record is its name, and what names it is a `SetFlag` action and every condition that asks about it.
A definition describes a kind, not a count and not a place.

**A module is self-contained.** A definition may exist with no placement — the module's castle
key is shipped for a script to look up — but never the other way round: a provision or an
occupant may not name a definition its own module does not hold. The document is the whole of
what a module is, and a reference out of it would be a reference into somebody else's catalogue,
which nothing in the file can resolve. So a blueprint the module does not author is copied into
it rather than pointed at — under the source's own resref, which is the only handle such a
blueprint has — carrying the source's words where the source has any and nothing but the id
where it does not. This is the rule the converted module forced: it names NWN's stock blueprints
for every one of its eleven occupants and twenty-two of its thirty-six placement records, and now
defines every one of them itself. `ItemDocument` enforces the rule on both sides: it refuses a
document whose placements name an unknown item definition and one whose occupants name an unknown
creature definition, the same walk answering the editors' refusal to remove or rename a definition
something still places.

### The items subschema

`items` holds the catalogue: `item_definitions`, the item records `ItemSchemas.md` describes.
The items document's own header keys are not repeated inside it — `module`, `system` and
`_notes` are the document's (§1), and `version` is the document's — the module window shows it
read-only, beside the module's own name, since it is the stamp the writer put on the file rather
than a field an author sets. Everything else about an
item — its aspects, uses, genre overrides, the fields the form does not draw — is that note's,
and its field registry is `item_schema.json`.

### The creatures subschema

`creatures` holds `creature_definitions`, and it is the items subschema one noun over: the same
`{default, overrides[]}` for a name, the same id alphabet, the same rule that a definition may
exist unplaced. The text grammar is the same one, so a person's `description` carries per-genre
overrides exactly as the name does, and both windows draw an override as one card per genre
holding that genre's two values (the item form's own `genre_override_card.tscn`). A genre's
description is one line there where the person's own is a passage: the card is the same scene on
both sides, and what a genre substitutes for a paragraph is a line. `CharacterSchema.md` is not this — its characters are the ones a player plays,
and a module defines the ones it places. The records are read at play: who is in a room is built
from the space's own occupants and the definitions they name (`ScriptsAndState.md` piece 2), and a
person the module means a player to fight carries the numbers the fight is fought with.

**What a person is worth in a fight.** A definition a module means a player to fight carries
`fight`: `caps` — the module's own word for the block, kept as every module writes it — the
percentile ability scores a conflict reads off them; `hp`, the play's hit
points for them, which is what a fight takes off them; and `yields_at`, the hit points at or below
which they give up rather than be beaten to none, absent (or 0) where they fight until they have
none. Every number in it is the play's own — the scores restated from the source's abilities, and
the hit points the author's, since the source's are a party's fight — and the source's own numbers
ride beside them in `as_written`, out of which the engine reads nothing: it is kept so the
restatement can be checked against the file it came from. A definition with no `fight` is no fault:
a module need not say what anyone is worth, and then the demo opponent stands in for them. Which
person a module means a player to fight is not written here either — the converter reads it out of
the source's own faction table, and it is a definition's `fight` that says what such a fight is
worth (`ScriptsAndState.md` §8; `Game._opponent_for`).

It is edited the items section's way too: the creatures editor (`screens/creatures_editor`) is
the section's list and its one Save, and a person's own fields — the tag, the default name, the
description, the conversation, the genre overrides and what the person is worth in a fight — are
set only in the window opened on that person (`screens/creature_editor`). The window draws the
fight exactly as far as the record states one: `Add fight` presses a block into being where the
module says nothing about a person, `Remove` takes it out, an ability the file does not name is
not invented — a score of 0 and a score never written are two different things — and a `Gives up
at` left empty writes no `yields_at` at all rather than a 0, which is the same thing to the game
and a different thing in the file. `as_written` is not drawn: it is the source's own numbers, kept
for a reader comparing the two files. That window is the one window that can also write: opened from the
module tree with no section window beside it, it reads the file itself, holds the session, and its
Save writes the creatures section — the section save the list uses, faults elsewhere reported
rather than refusing (`ModuleEditor.md` §8 q12). Opened from the list, it joins the list's session
and either Save is the same write; every Save merges the typing still held in every open window
before it writes (`ItemSession.merge_open_windows`). Closing a window never writes: it merges into
the session's tree, which the frame keeps for the run, and choosing another module or leaving the
app writes every held file (`ItemSession.flush`) and then closes the windows open on the module it
leaves.

The section exists because `items` alone made a person unable to be defined. An item
definition may exist without a placement — the module's castle key is shipped for a script to
look up and never put in a room — and a person's could not. The source ships six creature
blueprints, `guard001` (the authored Sebastian, with his name and his dialogue) among them, and
**no area places any of the six**: a script was supposed to, and a script is bytecode a document
cannot read. Without this section those six were lost, and with it the five that nothing places
are defined and standing nowhere. The converter puts `guard001` in an area by hand, from the map
square his blueprint names, and reports that it did.

### The conversations subschema

`conversations` holds `conversation_definitions`: one record per dialogue, so a conversation is
something the module can list, open, name and remove, rather than a run of spaces read out of a
location. A record is its resref and its entries:

```json
"conversations": { "conversation_definitions": [
  { "id": "p1_f7_inj_dog",
    "entries": [
      { "id": "e00", "text": "…",
        "actions": [ { "action": "SetFlag", "action_params": ["WeMet", "1"] } ],
        "options": [ { "label": "Farewell." },
                     { "label": "Who are you?", "goto": "e01" } ] }
    ] } ] }
```

- `id` is the dialogue's resref — what a space's `conversation` choice and a person's own
  `conversation` name, and half of every entry's played name — and is unique in the document.
- An entry's `id` is the conversation's own: `e00`, `e01`, as the converter writes them, unique
  among that conversation's entries and carrying no part of the resref. Every reference a
  document makes to an entry is already scoped to its conversation — a reply's `goto` and a
  choice's `entry` — so a rename moves none of them. What may not be shared is the name the
  loader builds from the two: it plays each entry as a space of the room that offers the talk,
  called `<resref>_<id>` at the conversation's home room and `<offering space id>@<resref>_<id>`
  in a second, so an entry may take neither a room's id nor another conversation's played name.
  A document keeping the older spelling (`<resref>_eNN` as the entry's own id) still plays
  correctly; its entry spaces are simply named with the conversation twice.
- An entry's `text` is the line the talk shows, with the same genre flags a space's text carries.
  Its `actions` are a space's list, in the same shape and for the same reason (§2): one script's
  work may be two things — a flag set and somebody sent away — and a line stating none at all does
  nothing but say its words, which is what the game reads as `ShowText`: showing the entry is not an
  action of the line, so none is written for it. Most of a converted module's entries state no
  actions for that reason, and only the ones the source's own conversation scripts did something on
  state any (`SetFlag`, `MovePerson`, `KillPerson`, `DamagePlayer`, `GiveThing`). The singular
  `action`/`action_params` an older document carries is read as a one-element list.
- An entry's `options` are the replies. A reply's `goto`, when it has one, names **an entry of
  the same conversation**, or **a space of the module** — the same where a room's choice may
  name (`options[].goto` above), and the way a reply whose words take the player along with
  somebody carries the play there: naming a space ends the talk, and the game sets the place
  and renders it, travelling if it is a space of another location. A reply with no `goto` is
  the end of the talk, and the game takes the player back to the space it was entered from.
  `requires` is a space option's, unchanged.
- The record is playable without a space: a dialogue nothing offers still exists in the section,
  and the converter's "Unplaced conversations" hub is a room whose choice names it.

**The entries exist as spaces only while a talk is played.** `ModuleDocument.build_regions`
expands a conversation's entries into the spaces of the location that offers it, tagged with the
conversation's resref, so the engine plays the talk as spaces while the document keeps the
record. Every room that offers the talk gets its own copy, named for the room
(`ModuleDocument.ENTRY_OF_A_TALK`), so the copies never share a name and a talk is played where
it was entered. A room's own copy is the one that keeps the plain `<resref>_<id>`, so a module
offering a talk from one room — every module the toolset has written — has the names it always
had.

It is edited as the creatures section is: the conversations editor
(`screens/conversations_editor`) is the list and its one Save — Add makes a record with one
entry and one way out, Rename follows the resref through every reference to the conversation (a
choice's `conversation` and a person's) and leaves the entries' ids and the replies that name
them exactly as they were, and Remove is refused while a choice, a person or another
conversation's reply still names it — and a conversation's own window
(`screens/conversations_editor/conversation_editor.gd`) types its entries and replies. Both join
the session the frame holds, and every Save merges the typing still held in every open window
first (`ItemSession.merge_open_windows`).

### The flags subschema

`flags` holds `flag_definitions`: one record for each flag whose state is somebody's — the flag's
name, and whose it is.

```json
"flags": { "flag_definitions": [
  { "name": "iTalkedToSebastian", "of": "character" },
  { "name": "iGoneToBoat", "of": "character" },
  { "name": "nFirstTimeTalked", "of": "character" } ] }
```

- `name` is the name a `SetFlag` action gives a number and a condition asks about, written once:
  the section holds no two records of one name.
- `of` is whose state the flag is, spelled `<kind>:<name>`: `character`, the play-through's own —
  the character the save carries a `character_state` for; `occupant:<tag>`, a person the module
  places, named by the tag the module placed them under, which is what a condition's `occupant`
  names and what `MovePerson` moves; `space:<id>`, a place, named by the space's id; and `world`, a
  fact nobody owns. An absent `of` says `world`, and so does a flag the section does not name at
  all.

**A flag is the state of the entity it is about.** That is the rule this section exists to let the
module state (`SaveSchema.md` q3, answered 2026-12-31): a flag is not one map of the play-through's
own but the state of one entity — the world's, the character's, a person's, a place's — and the
save keeps it with that entity, so a document that cannot say whose a flag is leaves the save
unable to place its number. It is what the source's own machinery did: a NWScript local variable
lives on an *object*, `SetLocalInt(oObject, sVarName, nValue)`, which may be the module itself, a
creature or a placeable, and the converted module's five flags are all `SetLocalInt` on the
*player* — a fact about the character, not about the world. The document had nowhere to say so, so
they were written as the world's. A declaration is that missing half.

Why a section of its own, rather than a subject at each use:

- A flag is named where it is set **once** and where it is asked **many times** — a converted
  conversation guards several of its openings on the same flag — so a subject at every use is one
  fact repeated, and a single use spelling it differently splits one flag into two states that
  never meet. Declared once, every use names the same one.
- It is a definition in this document's sense of the word: a record the module holds, named by
  other records all over the world, exactly as an item or a conversation is, with the same rule
  that its name is unique.
- A save cannot supply it. The document is the whole of what a module is and a save follows it: in
  which entity's record a flag's number is kept — the world's block in `flags`, the character's own
  state, a person's record beside their condition, a place's — is read out of this section and
  nowhere else.
- As a field on the entity instead — a person's flags under their occupant record, a place's under
  the space — the fact would be written where the *mention* is rather than where its holder is. §4
  keeps a provision with its holder because a placed thing has no being apart from a placement; a
  flag has one, the entity whose state it is, and that entity may be mentioned in a conversation's
  option and set by a room's action a region away. So a section of its own is the one place it can
  be declared.

**A thing may not be a subject.** A placed thing has no name of its own — `provisions[].id` is its
*definition's* id, and one definition may stand in several places — so a flag could not address one,
and a thing's own state is not a flag in the first place: its charges, its being broken, are the
save's record of the instance (`SaveSchema.md`, every entity's mutable state). The four kinds above
are the ones a document can name.

**An undeclared flag is not a fault.** The section names the flags that belong to somebody; one it
does not name is the world's, which is what every flag meant before the section existed. So a
document that declares nothing — every converted module today — is read exactly as it was, and no
name has to be declared before it can be set.

**Nothing yet reads or writes it.** No example file carries a `flags` section, no consumer exists for
any field of it in the checked-in MVP, and the converter writes none: it reads every flag out of a
source script as the world's, which is all the document could say before this section existed. The
declarations the converted module would carry are there to be read out of the table it already
keeps (`nwn_to_module.py`'s `CONVERSATION_SCRIPTS`, whose own note at `:2125` says the flags it
writes are `SetLocalInt` on the player), and writing them is the converter's half.

## 4. Provisions: held by the holder

A provision is the initial placement of instances of a definition. It is a relation between a
holder and a definition — a space, a placed container, or, in time, a character's starting
kit — and it carries placement information (`quantity`, and nested `contents`). It is kept with
its holder, under `spaces[].provisions`:

```json
"spaces": [ { "id": "River_001", "…": "…",
  "provisions": [
    { "id": "quiver", "contents": [ { "id": "arrow", "quantity": 10, "takeable": true } ] } ] } ]
```

`takeable` is whether a player may pick the thing up; absent is no, so a thing stands where the
module placed it. It is what a room reads before it offers to let the play carry something off, and
the source has its own line in the same place: what an area *placed* — a chest, a barrel, a tree the
author wrote about, the tracks somebody can follow — is scenery and furniture, and what it held
*inside* something, a chest's contents or what a person carries, is an item. The converter writes it
for the second and for nothing else (`nwn_to_module.py`'s `_placement`), which is why a converted
module offers Take on the club in the sack and not on the sack.

The same line is stated on the definition too, as `aspects.takeable`
(`ItemSchemas.md` §3-4): whether the *kind* is a player's to pick up at all, which is what the
economy hangs on — a chest has no price, no weight and nothing to resell. That is the kind's answer
and the same wherever the kind stands; the provision's is the nearer word about *this* copy — a
placement may say the one thing there may not be carried off — and it is the provision's answer the
room reads, since that is the one the game meets.

Why the holder and not either end, or a list of its own:

- The holder side cannot break: a placement inside a space cannot name a space that does not
  exist. Only the definition reference can dangle, and §3's self-containment rule forbids it.
- The holder is where the question is asked and edited — "what does this room start with?" is
  the room editor's question, and in Aurora it is the area editor's.
- The payload is holder-scoped: `contents` are placements inside a placement, not blueprints
  inside a blueprint. A definition of a quiver does not contain arrows; a *placed* quiver does.
- Under the definition it would make the catalogue carry places it cannot verify, and bloat a
  definition placed in many rooms with instance data.
- As a top-level list it would be a third section with no writer, and both of its ends could
  dangle. That is the right shape if placement ever gets a bulk tool of its own; nothing needs
  one.

A provision says what *may* exist — arrows *can be found* here — not that instances exist
before play. The instances, and their current placement, belong to the save (#127); which
provisions have already been drawn is save state too (§11 q17 of `ItemSchemas.md`).

### People are placed too

A person placed in a space is recorded there as an occupant, not as a provision, because a
provision names a definition and may say how many, and a placed person is one person: a
definition placed in twenty rooms says nothing about any particular one of them, while the
module already has a name for each person it put somewhere — the tag it placed them under.
That tag is the occupant's `id`, kept as the module writes it rather than folded the way a
definition's id is, because it is what the original's own scripts look a person up by
(`GetObjectByTag`), and because in the converted module it is the only thing telling two
characters apart whose tags differ only in case.

**A tag names one person across the module** (§7 q10, decided 2026-12-31). Two occupant records
sharing one `id` are refused — by `RegionsDocument` when an editor keeps one, and by the
converter's own check of what it wrote. A person the module names has a current state: what they
carry, the hit points they have left, where they are. That state is the save's, kept per person
(§3), so two records under one tag are either two people or one person in two rooms, and the
author wrote neither. A person who moves is placed once, where they start, and the move is an
action (§2): `MovePerson` erases the occupant record from the space it stood in and appends it to
the destination, so the room a player walks into holds them by the record the module gave them.
The converted module says it this way for the three the source placed twice as independent
objects — King Alonso, Trinculo and Stephano, each in the ship's hub and again where the island
keeps them. Each is placed once, in the ship, carrying the talk of the later room, and the first
arrival at the beach moves them on, that beach being the ship's only way out (`ONE_PERSON` in
`nwn_to_module.py`; the merge and the move are the tool's reading of the two names, not the
source's statement, and the module's notes say so). The MVP's own reader does not hold the rule
yet, so a hand-edited module could still carry a repeat.

An occupant still names the definition it was placed from, in `creature`, and the reference is
written the same way an item placement's is. Every creature an area of the converted module
places comes from a stock NWN blueprint the module ships no copy of, so by §3's
self-containment rule those blueprints are copied into `creatures`: the module's eleven
occupants name eleven of them between them, and every one of the eleven is held. The section's
twelfth record is the one blueprint the source itself authored, the person the converter put in
Sebastian's camp by hand — defined though no placement names him, because the camp's arrival
brings him in (`SpawnPerson`).

The division of the words between the two is the one §7 q6 asks about for a container's
`contents`, answered the same way: a definition carries what the blueprint says, a placement
carries what the author typed over it. So an occupant of the converted module carries `name` and
`conversation` where the area supplies them — the author renamed a stock appearance, or gave the
placement its own dialogue — and the one person put in an area by his blueprint carries neither,
because the blueprint is the only word on him and the definition already holds both.

What else travels with the occupant, each present only when the module supplied it:

- `name` — what a player is shown. Absent where the placement never named the person, which in
  the converted module is one of eleven: the seagull standing in the mushroom grove, placed
  unnamed from a stock blueprint, whose definition carries the name the converter's table gives
  it ("a seagull"). A person placed from a definition this module holds says nothing either
  where the definition has the word — the camp's Sebastian, whose authored blueprint already says
  "Sebastian", is the case, and he is brought in rather than placed.
- `conversation` — the dialogue the placement carries, by its resref. A space can hold two people
  carrying different conversations, so this is per person and not per space. The dialogue itself is
  a record of its own in the conversations section (§3), not a run of spaces: a choice states it
  in `conversation`, and `middleware/module/Conversations.gd` reads the section (the resrefs a
  document holds, one conversation's entries, where its first entry sits). The creature editor and
  the place form pick the resref from what the document holds and offer to open the conversation
  window it names; the place form treats its item, creature and destination pickers the same way,
  each carrying Open to the record it names. `ModuleEditor.md` has the foreign-key treatment and
  which gate refuses a name no definition answers.
- `appearance` — what the source says this one looks like, where that is more than a name. NWN
  keeps it in one number, `Appearance_Type`, a row of `appearance.2da`, and the model that row
  names is the whole of what a player sees of a creature: the original draws it and never says
  it, the way it draws a doorway or a chest, so a document that carried a person as a name and a
  conversation would be silent about the one thing the author chose that a player would have
  seen. The converter writes it from its own table of the rows it has words for (`APPEARANCES`
  in `nwn_to_module.py`), read off the placement rather than off the blueprint, because the
  placement is where the author chose it. The room names them by it — `ModuleText.here_lines`
  composes "Katana, a black panther", and where the placement names them nothing at all, this is
  all the room has. In the converted module it is Katana: she stands in the great hall placed
  from `nw_comfemale`, the stock commoner, and the author set her appearance to 202,
  `Cat_Panther`, where the blueprint it was placed from says a human woman. A row belongs in the
  table only where the room's own name for the creature does not already say it — the dog in the
  scrub and the seagull in the mushroom grove are 176 and 292 and are left out on purpose, since
  a line reading "Dog, a dog" would be the tool talking to hear itself — so an appearance
  missing from a document is the tool having nothing to add, not a reading that failed.
- `provisions` — what the person starts holding, in the same shape and by the same rule as a
  space's: held by the holder, so a person's kit is written on the person. The opening
  paragraph's "in time, a character's starting kit" is this holder; a placed person's holdings
  are the same relation, and only the holder differs.
- `hidden` — the room does not name them. They are standing here all the same, so everything else
  about them stands: their talk is still offered, a `StartConversation` on them still begins, and a
  condition asking for them by `occupant` still holds. It is the one place their being unseen is
  read, in `ModuleText.here_lines`, which skips them in both of its lines — the "Here: …" line and
  the "… is here, and has nothing to say." line. The converter writes it for a creature whose spawn
  script makes it invisible, which in the converted module is Ariel: she is `ariel_e9stealth`'s
  permanent `EffectInvisibility`, and the source's own `ariel_e9` makes her speak first, so The
  woods gains the same guarded arrival the camp has for Sebastian — a `StartConversation` asking for
  her by `occupant` on a first arrival — and she is heard before she is seen. A `Speak` line of hers
  is still attributed to her: what was said was said, and a room that kept quiet about it because
  nobody could see the speaker would be the worse lie.

The space's prose and its occupants are written from one pass over the module's placement, so
the text that says who is here and the record that says who is here cannot disagree. See
`ScriptsAndState.md` for what the original does with the people it places, and which of those
behaviours each later piece owes.

## 5. Where this shape came from

The repository holds ten module XMLs, six distinct contents, in three shapes:

| shape | what it is | loadable by the game? |
| --- | --- | --- |
| `<root><Region><Location><Space>` | the tree — `Module_Demo_003_Loc`, four copies | yes; the XML fallback loader (`runXML_NodeBuilder()`) reads it, and `Module_Demo_003_Loc.json` is the same tree in the format the game loads by default |
| `<root><Location><Id>` | a flat list of spaces; "Location" means what is now a Space | no — no `<Region>`, so the loader finds nothing |
| `<root><Node_Boat0><Id>` | the flat JSON shape pasted into tags | no |

The tree is the only shape either loader understands, and the live 003 is its newest copy (18
spaces; earlier copies have 13 and 15, the 15-space copy does not parse — a doubled `<Space>`).
`Module_Demo_003_Loc.json` was produced from the live XML and compared with it as data: same
regions, locations, spaces, texts, options, parameters and start flag, in the same order.

Importing the two older shapes is open (§7). What the corpus already shows is that module XML
fails silently when hand-edited — one file does not parse, and the game's parser walks past what
it does not understand — which is the case for a JSON document whose validator refuses a file
rather than half-reading it.

## 6. Aurora

Aurora — the Neverwinter Nights 1 toolset — has a known format, but not a text schema. A module
is a `.mod` file: a BioWare ERF container of binary GFF resources, documented field by field by
the community (Torlack's GFF notes, the NWN Lexicon, and open-source readers such as xoreos).
Its model is what this document borrows:

| Aurora | here |
| --- | --- |
| the module record (`module.ifo`): module properties, the list of areas, scripts, factions | the document header (§1) |
| an area: its properties and the objects placed in it | a location, with its spaces |
| a placed object in an area, referencing a blueprint by name | a provision, referencing a definition by id; or an occupant, referencing a creature definition |
| a blueprint (item `.uti`, creature `.utc`, placeable `.utp`, …), shared from the palette | a definition in `items` or in `creatures` |
| the local variables of an object — the module's own, a creature's, a placeable's (`SetLocalInt(oObject, …)`) | a flag, and the entity it is the state of (§3) |
| a runtime object created from a placed object | an instance, held by the save |

Two differences to keep in view. Aurora's areas are continuous maps with coordinates, while a
location here is a group of discrete spaces, each a node with prose and choices — so placement
here is "in this room", not "at this position". And Aurora's binary format is not worth copying:
what it gets right is the layering — blueprint, placement, instance — which is the layering in
§4 and in `ItemSchemas.md` §5.

Both halves of the palette have their counterpart here, which is the correction the converted
module forced: a `.uti` becomes an item definition and a `.utc` a creature definition, and a
placed item a provision and a placed creature an occupant. A person is placed *and* defined;
only the record of where they stand is an occupant. §4's "People are placed too" is the rule
that separates the two.

## 7. Open questions

| # | question | issue |
| --- | --- | --- |
| 1 | One `version` for the document, or one per subschema so `regions`, `items`, `creatures` and `conversations` can change independently? | #120 |
| 2 | What happens to the two pre-tree XML shapes: refuse them as not modules, or import them by wrapping their elements as spaces in a named location? | #120 |
| 3 | Aurora has entities beyond areas and their objects — conversations, stores, scripts, factions. Which of those live at the module level here, and which in a location? The converted module answers the first of them: a conversation is a module-level record of its own (§3), offered from a space's choice and carried by the creature definition and occupant a person is placed as, its entries expanded into the location that offers it. Stores, scripts and factions are still open. No module XML has any of them yet. | #120, #129 |
| 4 | Is a location or a space the placeable-object level (Aurora's area)? Placement today is per space; an object placed "in the area" has no expression. The converted module put an area's placed objects on that area's hub space, which is a choice, not an answer. | #125 |
| 5 | Provisions are "what may be found"; when and how often does a provision materialise, and how does the save record which have? | #125, #127 |
| 6 | Should a container's `contents` be a provision at all, or the container definition's default kit, with per-placement overrides? Today the placement carries them — and the creature side has already answered it that way, since an occupant keeps only the words its own placement supplies. | #125 |
| 7 | Start: one flagged space, or a module-level `start: {region, location, space}` when the first space and the flagged space may differ? | #120 |
| 8 | Does the module toolset edit placements, or is a placement its own editor? The holder rule assumes the former. | #125 |
| 9 | A flag about a *thing* cannot be written: a placement carries its definition's id and no name of its own, so nothing can address one copy — and a thing's own state is the save's instance record anyway (§3). Does a placement ever want an id, or is the answer always the instance? | #125, #127 |
| 10 | **Decided: a tag names one person across the module.** An occupant's tag is the name a person's flag is kept under, and the game answers a condition about them from the space they are being asked in (`Game._person_is_here`), so a person's state — their hit points, what they carry, where they are — is held per tag in the save. Two placements under one tag would then be one person in two rooms or two people the game cannot tell apart; NWN allowed both as independent objects, and the converted module's source did it for three named characters. The document now refuses a repeat (`RegionsDocument`), the converter refuses to write one and instead places the person once and authors the `MovePerson` that takes them where the source placed a second copy (`ONE_PERSON`; §4, "A tag names one person across the module"). The cost: the source's three second objects carried nothing of their own — no kit, no appearance — so the merge loses only their separate names (the hall's copy was plain "King") and takes the later record's conversation onto the one that stays, which the run's notes say. | #125 |
| 11 | **Decided: a section window like the conversations editor's.** No other record holds a flag — nothing places one — so nothing else in the document has a reason to carry its row (§3), and the section row in the module tree is the one door, onto a list that declares, moves a subject and removes. The decision and what it cost are `ModuleEditor.md` §8 q17. | #120 |

## 8. The registry

`module_schema.json` is this note's field set as data, in the same shape as `item_schema.json`
for the items subschema: one row per field with its shape, the consumers that interpret it,
whether a consumer exists yet, the issue that owes it, and whether the example demonstrates it.
`shown_in` names `module_demo_003` for the fields the transformed file demonstrates, and
`module_demo_004` for the provision, occupant and creature rows, which only the converted file
demonstrates — the transformed module places nothing and holds nobody. No code loads either
registry; they are kept in step with the notes by hand, and a field may not enter an example
file unless it has a row here. `occupants[].hidden` was the row that rule was missing: the
converted module carries it for Ariel, the loader and the room read it, and the module window
draws it, while the registry had no row for it at all.