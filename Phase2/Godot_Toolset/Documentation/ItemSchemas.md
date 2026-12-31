# Item definition schema

Design note for how an item is described by the toolset's item creation wizard and stored
for the game to use.

**Status:** proposal, not yet agreed. Nothing on the runtime side exists — see §12 and §13 — and no
module writes or reads an items file. The definition half is implemented on the branch
`ccady/120-item-creation-wizard` (PR #123, draft): the wizard edits item definitions, and
`ItemDocument.gd` loads, validates and saves the per-module items file, stamping
`module-schema-draft-1` into every one it writes. That branch also edits what the file says
about the module rather than about one of its items — `module`, `system` and `_notes`, in
§4 — and is where the system moved from the item to the file.

The items document is now the `items` subschema of the module document — one file per module,
holding its regions and its items, `ModuleSchemas.md` — and a provision is held by the space it
starts in rather than listed beside the definitions (§5, §9). The toolset writes that document:
the frame writes a new one from File > New module... or opens one from File > Open module..., and
the items wizard edits its `items` section, and a companion items file begun before it held the
items is read as one — its definitions lifted into `items`, its regions empty — and written back
in the module shape. Everything in "Open questions" is undecided; the parts marked *decided
here* are proposals that need sign-off.

Related:

- Issue #120 — add an item creation wizard (this is the design it needs)
- Issue #121 — rename the `OPEND6_FANTASY` game system id to `OPEND6`
- Issue #122 — decide the damage scale across game systems
- `Phase2/Godot_Toolset/Documentation/ModuleSchemas.md` — the module document that holds this
  as its `items` subschema, and the spaces that hold the provisions
- `Phase2/Documentation/Wireframes/ItemCreationWizard/` — the wireframe this is derived from
- `Phase2/MVP/Game/bcirpg_game_mvp_2024_0831A/globalScripts/Char_Capability.gd` — the only
  runtime model for anything item-like today
- `Phase2/MVP/Game/bcirpg_game_mvp_2024_0831A/_userFiles/Module_Demo_001.json` — an early module
  in the old flat JSON shape (and not valid JSON as written: it ends in a trailing comma), with
  the game's unused JSON builder beside it
- `Phase2/Godot_Toolset/Documentation/GenreDatabaseSchemas.md` — an earlier, thinner sketch
- `Phase2/Godot_Toolset/Documentation/item_schema.json` — the items subschema's field registry of
  §10 as data: one row per field, with its shape, its consumers, and whether an engine consumer
  exists yet. The module document's own rows are in `module_schema.json` beside it

## 1. Three naming axes

An item has one identity and two kinds of display name. Only the identity is safe as a key.

| axis | field | varies by | example |
| --- | --- | --- | --- |
| Identity | `id` (wireframe: *Item Tag In Toolset/Code*) | nothing | `small_shield` |
| Genre | `name` (wireframe: *Item Name For Genre*) | genre | `Small Shield` / `Hand-held Force Field` |
| Game system | not stored on the item | game system | the sheet's own label, derived at display time |

`id` is the machine key, and three consumers match on it, so it must be stable and
markup-safe:

- `**/id**` flags in module text (`Game.gd` `flags_fix()` splits on `**` and treats `/` as
  the header)
- `capability.name`, because `PcConflictStats._find_cap()` looks capabilities up by name and
  asserts when one is missing
- save files

Safe alphabet: lowercase `[a-z0-9_]`. Renaming an id after items exist leaves dangling
references and nothing validates that today.

*Decided here:* `id` is the key and never a display name. The wizard edits one
`(genre, name)` pair at a time; the record holds the whole list.

## 2. What is data and what is code

**Genres are data with a hardcoded default.** The list lives in `_userFiles/GAL_test.json`
(`"GENRES":["FANTASY", "SCIENCE_FICTION", "MYSTERY"]`) and is read through
`GAL_Lookups.get_genre_options()` (label constant at `:10`, function at `:49`). Code
hardcodes only the fallback — `playerSettingsTemplate.gd:18` `var genre_options = ["FANTASY"]`
— and appends everything except the literal string `"FANTASY"` (`SettingsMenuConfig.gd:149`).
An enum was attempted and abandoned (`#enum Genre_Option {FANTASY}` at
`playerSettingsTemplate.gd:6`). The toolset can already write this file: the genre
substitution wizard emits the same `GENRES` / `REPLACEMENTS` shape. The names the toolset
itself offers are its own list, `middleware/genres/GameGenres.gd`, since `ccady/120-item-creation-wizard`
— beside the systems list, `middleware/systems/GameSystems.gd`, and not a constant in the
widget that draws them: a list a widget holds is one no other reader of the same names can
spell. Both are copies of the game's data, canonical at the time of writing.

**Systems are two lists that can disagree.** The data list is `GSP_test.json`
(`"GAMES":["OPEND6", "BFRPG", "BCIRPG_PERCENTILE"]`, via
`GSP_Lookups.get_game_options()`, label at `:12`). The second list is implicit: the converter
path is built from the id,

```gdscript
# GSP_Lookups.gd:139
conversion_file_path = global_path_prefix + "Convert_" + game_system_used + ".gd"
```

so the set of usable systems is the set of `Convert_<id>.gd` files. The two are out of sync
in both directions: `D20_Converter.gd` exists with no system id mapping to it (it is used
directly by `ConflictManagerD20`), `BCIRPG_PERCENTILE` is listed with no converter at all and
is special-cased by literal string in `Character_Add.gd:117,209`, `ImportCharacter.gd:83,257`
and `Game.gd:85`, and an older tree listed `DUNGEONS&DRAGONS` with no converter on disk —
picking it prints `"Error finding conversion rules in library "` and then dereferences null.
Nothing in the toolset edits `GAMES`; it is hand-edited JSON.

**Conclusion for this design:** the genre axis has a live consumer and the system axis
mostly does not (see §13), so the two are modelled differently. Names are per genre and
stored on the item. The system is declared once per module and is not a key.

## 3. Aspects

An item is an identity, a list of optional **uses**, and a set of optional **aspects**. An
aspect's presence *is* the boolean — there is no `is_weapon` flag, because
"damage dice with no weapon" would then be a representable state.

```
module document
├── module, system, _notes    stated once for the module (§4)
├── regions                   the module tree (ModuleSchemas.md §2)
└── items
    └── item_definitions
        └── item
            ├── id, stackable
            ├── name / description   default + per-genre overrides
            ├── economy              cost, weight, resale_value
            ├── skill_gate           skill, required_level, refusal
            ├── uses                 [ { id, requires, skill_gate, resolution, description, effect, consumes } ]
            │   ├── requires         optional, same shape as a space choice's (ModuleSchemas.md §2)
            │   ├── skill_gate       optional, same shape as the item's
            │   ├── resolution       auto | check | contested
            │   └── description      { success, failure, empty }, each genre-mapped
            ├── aspects
            │   ├── takeable         (flag)
            │   ├── weapon           damage, damage_modifier, range
            │   ├── equip            slot, defense
            │   ├── container        slots
            │   ├── charges          max, recharge, reload
            │   ├── plot             (flag)
            │   ├── scripts          [ids]
            │   └── breakable        hp, hardness
```

This is the wireframe's own layout: each conditional field sits beside the toggle it belongs
to — `Is Weapon?` → *Damage Dice* + *Damage Modifier*, `Is Equippable?` → *Armor Class*,
`Is Ranged?` → *Max Range*, `Is Consumable?` → *Use(s)*, `Is Container?` → *Number Of
Inventory Slots*. The wireframe draws those toggles as radio circles, but they must be
independent checkboxes: a shield is weapon **and** equip, a rifle is weapon **and** ranged, a
backpack is container **and** wearable.

One group is the toolset's own rather than the wireframe's: `breakable`, drawn as a `Breakable?`
checkbox with *Hit points* and *Hardness* beside it. The wireframe has no such field, because the
questionnaire it came from describes items rather than the scenery a bash works on, and the pair
the source states on a placeable is the pair that was missing from the format. It sits with the
other toggles because it is the same kind of fact — what the thing *is* — and is its own group
rather than a field of the `bash` use for the same reason `equip` is not a field of a verb.

`takeable` is the toolset's too, and first in the aspects, because it is the first question the
source asks of a thing: whether it is a player's to pick up at all. The wireframe draws *Cost*,
*Weight* and *Resale value* unconditionally, but they describe a thing in a hand, and a chest, a
barrel or a tree the area places is a piece of the place — it has no price, no weight and nothing
to resell. Stated on the definition it is the kind's answer, which is the same everywhere the
kind stands; the source draws the line by object type (`.uti` item versus placed placeable or
door), which is what the converter reads. A provision may still state its own answer over it,
since a placement is the nearer word about that one copy (§5).

Every field in the table below is drawn as one panel headed by its own switch: the switch is the
group's name, and the rows it decides sit inside the panel, so the dependency is visible in the
form's shape rather than implied by proximity. What an unticked switch does to those rows —
grey them and put them out of reach, or take them out of the form — is one decision, stated once
in `user_interface/gated_group.gd` (`WHEN_CLOSED`, `disable` today), so every aspect on the item
form and on a use card follows the same rule and changing the rule is one word. A flag with no
rows behind it — `stackable`, `aspects.plot` — stays an ordinary checkbox, since a switch that
heads nothing has no group to say it with.

Dependency rules:

| field | requires |
| --- | --- |
| `economy.cost`, `weight`, `resale_value` | aspect `takeable` |
| `weapon.damage`, `damage_modifier`, `range` | aspect `weapon` |
| `range.max_range` | `range.type` is `ranged` or `thrown` |
| `equip.defense`, `equip.slot` | aspect `equip` |
| `container.slots` | aspect `container` |
| `charges.max`, `recharge`, `reload` | aspect `charges` |
| `breakable.hp`, `breakable.hardness` | aspect `breakable` |
| `uses[].description`, `uses[].effect` | a `uses` entry |
| `uses[].resolution.skill`, `modifier` | `resolution.kind` is `check` |
| `uses[].description.failure` | `resolution.kind` is `check` or `contested` |
| `uses[].consumes.charges` | aspect `charges` |
| `uses[].consumes.quantity` | the item is `stackable` |
| `uses[].consumes` as `true` | nothing: the use spends the thing itself, not a pool, so it needs neither `charges` nor `stackable` |
| `uses[].skill_gate.skill`, `required_level`, `refusal` | `uses[].skill_gate` is present |
| `skill_gate.required_level` | `skill_gate.skill` is set |
| `skill_gate.refusal` | `skill_gate.skill` is set |

## 4. Field meanings

Wireframe label in brackets where it differs from the field name. The first three rows belong
to the file rather than to an item in it: they are stated once, above the list of definitions,
and a record that carries one of them anyway keeps it — see §6.

| field | meaning | notes |
| --- | --- | --- |
| `module` | the module this file holds the items of | §9; not typed: the wizard reads it off the file's name, which is the module's name + `_items.json`, so the name the file claims and the name it is written under cannot drift apart |
| `system` | the game system every number in this file is written in | §6; the wizard offers the toolset's list and keeps an id the list does not carry, rather than rewriting the file |
| `_notes` | author comments stored as data; never read by the engine | kept as an array of strings, one note each; the wizard shows one per line |
| `id` | stable machine key | §1 |
| `stackable` | can hold a quantity and be split, merged, counted | definition property, not an aspect |
| `name.default` | fallback display name | |
| `name.overrides[]` | per-genre name | §7 |
| `description.default` | fallback catalogue text, [Base Desc] | the converter gives a potion a line about the bottle and never its effect, so what a thing does is learned by using it (§11 q30) |
| `description.overrides[]` | per-genre description | §7 |
| `economy.cost`, `weight`, `resale_value` | metadata | authored by the wizard as three plain whole numbers — *Cost*, *Weight* and *Resale value* — and read by nothing at play yet: currency and units are still open (§11 q8), which is a question about the unit rather than about whether the field can be written. 0 is the form's "none", the way a 0 hardness is, so a number cleared to nothing leaves the key out. Written only on a takeable kind (§3's dependency table): a thing a player cannot pick up has no price, no weight and nothing to resell, so the three rows are greyed without `aspects.takeable` and a record that states them anyway is refused. The converter fills `cost` and `weight` on the kinds it makes takeable: `cost` is the source's own `Cost`, written on every thing it places and on the blueprints it ships; `weight` is `baseitems.2da`'s `TenthLBS` by the source's `BaseItem`, because the source states no weight anywhere and the base item is the whole of what a thing weighs. Both are carried as the source's own numbers — gold and tenths of a pound — until §11 q8 settles the currency and the unit; `resale_value` has no source at all, so the converter writes none. The form draws the three rows inside one panel, which the `Takeable?` box heads: they are what that answer means |
| `skill_gate.skill` | character capability consulted to use the item, [Skill Used] | a capability by name, e.g. `Melee Combat`, `Weapons` |
| `skill_gate.required_level` | minimum to use, [Required Skill Level] | a pre-check, not a roll: the capability's score is compared before the attempt. Whether falling short hides the use or only refuses it is open (§11 q4) |
| `skill_gate.refusal` | text shown when the pre-check fails | has no wireframe field; the wireframe's *Used Desc* is the success message. Neither `failure` nor `empty` — the attempt never happened, and it is the character that falls short |
| `uses[]` | what the item can be used for. The wireframe's *Used Desc* and *Use(s)* are the one-entry case | §8; each entry is a use of the item, with its own verb, resolution, text and effect, not a field of the item |
| `uses[].requires` | what the play-through has to be before this use happens at all | the same shape and the same tests a space's choice and an action state (ModuleSchemas.md §2), read by the same reader in the game, so a use and a choice cannot come to disagree about what a condition means. A lock is written this way: the converter reads a placement's own `Locked` and `KeyName` and puts the key's id on the use that opens it — `{"id": "open", "requires": {"carries": "castlekey"}}`. A use whose condition does not hold is still **offered** and refused when it is chosen, rather than hidden: a chest a player is told about is better play than a chest with no way to touch it, which is also what the original's engine did |
| `uses[].skill_gate` | a second, per-use gate, same shape as the item's | makes one use refused while another is offered — `zap` needs `Arcana`, `throw` needs nothing. Both gates apply, the item's first |
| `uses[].resolution` | how the attempt is decided: `auto` always succeeds, `check` rolls against one of the character's capabilities, `contested` rolls against a target | defaults to `auto`. `auto` uses have no reachable failure, so the wizard greys the *Failure* field for them and writes nothing into it, the same way *Damage Dice* greys without `weapon` — the form's own rule is that a field out of reach stays where it is and loses the light rather than vanishing, so the row does not move under the author's hand |
| `uses[].description` | the use description, as three messages: `success`, `failure`, `empty` | the wireframe's *Used Desc* is the success message alone. Each message is `{default, overrides[]}` like `name` (§7): the text names the item, so it varies with the genre. `failure` is only reachable when `resolution` is not `auto`. The converter writes a potion's `success` in its own words, from the spell the source casts (§11 q30). The message is said when the use comes off and not before: what a potion *is* stays the name and description's business, and the converter writes neither from a spell |
| `uses[].effect.stats[]`, `uses[].effect.amount` | stat impact of this use, [Affected Stats] + [(Bonus/Penalty)] | maps to `impact_target` + `impact_amount`. The backend is in the play's own percentile units — points of the 0–100 Health pool `health_max()` bounds — and the converter fills it on the healing potions from the source's own `Cast Spell` property (property 15 → `iprp_spells.2da` → the spell), reading each spell's hit points as points of that pool: Cure Light Wounds 10, Cure Moderate Wounds 19, Heal the whole pool, with the source's notation kept in `raw` (§11 q28) |
| `uses[].effect.duration` | how long the effect lasts | a level like `amount` beside it: the author's own notation in `raw` and the number the game reads in `backend`, or null where nothing has settled the scale. Authored now as a notation and a number, like every other level; the unit is #120's question and stays open. The play measures no time, so nothing applies or reverts it yet — a temporary effect like the beer's Intelligence decrease waits on the play's first clock (§11 q29) |
| `uses[].consumes` | what this use costs | two forms. An object draws on what the thing holds: `{ "charges": n }` requires aspect `charges`, `{ "quantity": n }` requires `stackable`. `true` is a use that is the thing's own last — it spends the thing rather than a pool, and the instance is taken when the use comes off, whatever charges it still holds — so it requires neither, and its `empty` message is unreachable. `false` is refused: a use that costs nothing leaves the field out (§8) |
| `weapon.damage` | damage, [Damage Dice] | written in `system` notation (§6) |
| `weapon.damage_modifier` | [Damage Modifier] | |
| `weapon.range.type` | melee / thrown / ranged, [Is Ranged?] | folded into the weapon so a potion cannot be ranged |
| `weapon.range.max_range` | [Max Range] | backend `use_range` is feet |
| `equip.slot` | the place the item is worn in: hand / finger / head / neck / ear / body / back / waist / leg / foot, [Is Equippable?] + [Is Wearable?] | one field replaces both flags (§11 q3); the toolset's list is `middleware/slots/EquipSlots.gd`, the conventional humanoid paper doll. A slot is a category, not a capacity: how many hands or fingers a wearer has is the character's, and what an item that fills two places says is §11 q24 |
| `equip.defense` | defence contribution, [Armor Class] | written in `system` notation (§6) |
| `container.slots` | [Number Of Inventory Slots] | ambiguous: capacity of the container, or slots the item occupies. A container that states no count is given one when the document is read and written — the most things any one placement of it holds, or 1 when nothing is placed in it — because NWN says only that a placeable is a container (`HasInventory`), never how much it holds; a count that is there but not a number is still refused |
| `charges.max` | [Use(s)] | the pool all uses draw on; `uses_current` is instance state, not part of the definition |
| `aspects.takeable` | whether the kind is a player's to pick up at all, [Takeable?] | absent means no: a chest, a barrel or a tree the area places is a piece of the place, and has neither a price, a weight nor a resale value — which is what ties `economy` to it (§3's dependency table). The converter writes it on what the module ships as a `.uti` and on what the source held inside something, and not on a container, a door or scenery. A placement's own `takeable` is the nearer answer over it where that copy may not be carried off (`ModuleSchemas.md` §4) |
| `aspects.plot` | [Is Plot Item?] | cannot be sold or dropped; no runtime support |
| `aspects.scripts` | [Script(s) To Attach] | undefined; nothing in the repo uses the phrase |
| `breakable.hp` | what a bash takes off it, [Hit Points] | the source's own number, in the units a bash already works in, so nothing is restated — unlike a creature's `fight.hp`, which is the play's number with the source's kept beside it in `as_written` (ModuleSchemas.md §3, the creatures subschema) |
| `breakable.hardness` | what every blow is blunted by before its hit points are, [Hardness] | optional, and a thing that states none is a thing whose damage is not blunted — which is what a stated 0 means too, so the converter carries the source's own 0 rather than dropping it |

**Hit points and hardness** are the one pair of numbers an object carries in the source and no
one invents. NWN states `HP` and `Hardness` on the placement itself, so the converter copies
them onto the definition as they stand (`nwn_to_module.py`'s `breakable_from_the_source`),
reading them off the placement the way it reads the verbs. Where a kind's placements disagree it
writes no aspect and reports the disagreement rather than picking one of them. The aspect states
no more than the two numbers: whether a thing can be bashed is said by a `bash` use on the
definition, so the tracks — a plot the author ticked — carry their 15 and 5 and offer no bash,
and `aspects.plot` keeps its own meaning (cannot be sold or dropped) rather than doubling as
bashedness. Damage comes off the hardness first and the hit points after. Nothing reads either
number at play yet; the bash that would is #128.

## 5. Definition, provision, instance, placement, projection

Five layers. The wizard authors the first two; the game creates the rest at run time.

**Definition** — the record in this document. Shared within the module's items subschema,
genre-parameterised, no mutable state.

**Provision** — held by the holder it starts in: a space carries `provisions`, a list of
`{ id, quantity, contents? }`, and a placement's own `contents` hold what a container starts
with. It says what *may* exist there. It is not an instance: a room "having" a quiver of ten
arrows means ten arrows can be found there, not that ten arrow objects exist before play
begins. A provision is a relation between a holder and a definition, and it is kept with the
holder rather than with either end: the space, or a placed container. A character's own things are
not provisions: a character holds *instances*, each carrying the definition it is read by
(`CharacterSchema.md`, its `inventory`), because a provision says what a module may place and a
character's kit is not the module's to place. Under the module document a provision means the
space (`ModuleSchemas.md` §4); the definition holds no placements, and the catalogue knows nothing
about places.

A provision may state `takeable` too, and it is the nearer answer over the definition's
`aspects.takeable`: the definition says whether the *kind* is a player's to pick up at all, and
the provision says whether *this* copy may be carried off where it stands. The instance is made
from the provision's answer, so the game reads the placement; the definition's answer is what the
form shows as the kind's own and what the economy hangs on.

**Instance** — created at run time, from a provision or a grant: `{ id, definition_id,
source_module, quantity, charges_current, equipped, takeable, container_contents, snapshot,
placement }`. Mutable, and the shape the game holds: `gamePlay/ItemInstance.gd` validates it,
`Game._materialise_provisions()` makes one per provision when a game begins, and a save keeps
them (§12). A unique item is one instance; a stackable item is one instance per stack.
`placement` is what tells a thing in a room from a thing carried; `takeable` is the module's
own answer to whether a player may carry it off where it stands, absent meaning no
(`ModuleSchemas.md` §4), and it travels onto the instance so a save remembers it and a thing
put down can be picked up again; `snapshot` is the portability note below, taken when it is
picked up.

**Placement** — where an instance is: a space, a container, or a character's inventory.
Modelled as a field on the instance, but it is the part that changes constantly and the part a
save must record (#127).

**Projection** — the `Char_Capability` the game checks, derived from definition + character +
instance. The item supplies damage, range, defence and charges; the character supplies
`score`, from `skill_gate.skill`. The conversion document's pistol (score 54, damage 25,
13 uses) is a projection: 54 is the detective's skill, not the gun's.

**Portability.** A definition is module-scoped, but an instance can leave the module on a
character. So the instance records `{ definition_id, source_module }` and a snapshot of the
definition it is read by — §5's whole record, not a handful of values — and it is taken the
moment a thing leaves its module rather than when it is made, so a thing standing where the module
put it is the module's and a thing picked up is its own (`Game._carried_record`). From then on
what the thing *is* — its name and words, its `uses`, what it is worth in a fight — is read from
the snapshot laid over the module's definition of the same id (`Game._definition_of`, handed per
holder by `Game._definitions_for`). Editing a definition therefore does not retroactively change
items already picked up, which is usually the behaviour you want: a blueprint fix should not alter
an existing save file silently. It is also what lets a thing be carried from one module into
another, and what lets a thing be written at all for a module that has never heard of it: a
snapshot with no definition under it *is* the definition, which is how a character can own a thing
no module holds (authored in the character editor's Items section, `CharacterSchema.md`, and read
back by the same rule — a copy is not a reference, so nothing is reconciled). A snapshot in the
older words-alone form —
`{name: "a lantern"}` — is read as the texts a definition states
(`ModuleDocument.kept_as_definition`).

**Consequence of composition:** an item with both `weapon` and `equip` cannot project onto a
single capability. `set_defense()` sums `score + modifier` over capabilities with `defend`,
and `get_percent()` returns `score + modifier` for attack rolls — one number cannot be both a
bash accuracy and a defence contribution. Such an item projects to two capabilities, so the
derived-capability naming needs a suffix convention (`small_shield`, `small_shield_defense`).

## 6. Notation: one system per module

The file declares `system` once, beside the module's name. Its items' numeric fields are
written in that system's notation, converted to backend values when the item is saved, and the
raw notation is kept alongside — the same arrangement a capability already uses, where `score`
holds the backend number and `Game_Raw` holds what the source system said.

One system for the whole file, rather than one per item, is the shape the wizard writes on
`ccady/120-item-creation-wizard`: the system belongs to the module, so a file cannot hold two
items that disagree about how their numbers are read. A record written before the move may
still carry a `system` of its own. It is read — a file whose items all agree on one and which
states none is shown as that one — and never rewritten on load; a save writes the file's and
leaves the records' where they were.

```json
{
  "system": "OPEND6",
  "items": {
    "item_definitions": [{
      "id": "wand_of_sparking",
      "aspects": {
        "takeable": true,
        "weapon": {
          "damage": { "raw": "STR+1D", "backend": null }
        }
      }
    }]
  }
}
```

`backend` stays null until #122 decides the scale.

Two properties of the existing conversion pipeline force keeping both:

- **It is lossy.** `Dice = 1 + floor(Percentile/25)`, `Bonus = floor(remainder/10)`. `3D+2` →
  70 → `3D+2` round-trips, but 74 and 99 both collapse. Storing only the backend value
  silently changes what the author typed.
- **It is one-way.** `Convert_OPEND6.gd` `FUNC_1()` converts notation → percentile;
  the reverse exists only as a comment and `GSP_Lookups._build_output_char()` is a stub. If
  only the backend value is stored, nothing can reproduce the notation.

Fields written in the system's notation:

| field | example |
| --- | --- |
| `weapon.damage` | `3D+1` (D6) |
| `equip.defense` | `+1D+2` (D6) |
| `uses[].effect.amount` | `+1D` vs a flat number |
| `skill_gate.required_level` | dice, or 1–20, or 0–100 |
| `economy.weight`, `economy.cost`, `resale_value` | units and currency |
| `weapon.range.max_range` | metres vs feet |

Counts and structure are not: `stackable`, `charges.max`, `container.slots`, `plot`, `name`,
`description`, `uses[].consumes`, and the presence of aspects are system-neutral.

Units follow from the system — D6 is SI, the D&D family is imperial — so a small
`system → units` table replaces a unit field on every weight and range.

**Display resolution** is therefore: the item's own notation for the item's own system; the
converted backend value for play. If the running system differs from the item's and no
converter exists for that field, show the backend value; do not silently show a foreign
notation.

The backend is in the game's own scale and not the notation's, which is what makes the two
necessary rather than redundant — and it is the scale a fight rolls against, so a number typed
in the notation's own units is worth nothing there. A character of the D&D family is read as a
percentile one and converted per roll: `D20_Converter.FUNC_1()` is `round(percent/5) + 1` and
the modifier is `(score - 10) / 2`, so **ten percentile points are one point of the
twenty-sided roll**. A shield whose notation says `+2` therefore carries `20` as its
`equip.defense.backend`, and a `weapon.damage_modifier` of one point on that roll is `10`. This
is the scale #122 inherits: it decides whether an author still types it or a converter
derives it.

**Rejected in this revision:**

- *Per-field notation lists* (a `damage` holding D6 and BFRPG values, a separate `defense`
  list, an ordered per-field resolution rule). The codebase converts a whole character once
  with a single `game_system_used`, not field by field, and nothing converts items at play,
  so per-field multi-system values buy nothing and add a resolution order to reason about.
- *An `(id, system)` variant table* held at the same time for hand-tuned fidelity. It is the
  natural place to grow if a second system's values are ever needed — a row keyed
  `(id, system)`, never per-field lists — but it is not justified yet.

**Today's blocker:** there is no damage converter at all, in either direction, so an OpenD6
item's damage cannot be converted to backend terms. That is #122, and until it is decided the
`backend` value for damage (and for defence) is either entered by hand or left null.

## 7. Default name, description and use description, overridden per genre

Chain: **genre override → default → `id`**.

```json
{
  "name": {
    "default": "Small Shield",
    "overrides": [ { "genre": "SCIENCE_FICTION", "value": "Hand-held Force Field" } ]
  },
  "description": {
    "default": "A round buckler of bound planks with a central iron boss.",
    "overrides": [
      { "genre": "SCIENCE_FICTION",
        "value": "A palm-sized emitter that throws a shimmering disc of light." }
    ]
  }
}
```

Overrides can set `name`, `description`, or both. Per-field inheritance is more useful — a
genre may want a different name and keep the description — but it allows a genre to inherit a
description that no longer fits the name. Either accept that and have the wizard warn when a
genre overrides one field and not the other, or make overrides all-or-nothing per genre.

The use description takes the same shape, and so does each of its three messages. It names the
thing being used — a shield is bashed, a force field is pushed — so it has to follow the same
genre replacement as the item's name, or a science-fiction game reads "You drive the shield's
iron boss into the bandit." The failure and empty texts follow it too: what a spent force field
says is not what a spent flask says.

The wizard draws all of it. Each of the three messages has a row for its default, and each genre
the item is given words for has **one card holding that genre's three** — the same card, and the
same rule, the item's own `name` and `description` overrides are typed on. A genre is what the
item's name array and its description array have in common, so a form that drew the two as
separate lists would make the author keep one genre's two halves in step by hand; the same holds
one level down, where a genre's success, failure and empty belong to one use. Either of a card's
fields may be left blank — a genre that renames a thing and describes it the same way is an
override like any other, and the blank half writes nothing into its array.

## 8. Worked example

The items subschema for `Module_Demo_003_Loc`: the `items` value of the module document
(`ModuleSchemas.md` §1), holding its item definitions. The document's header — the module, the
one system its numbers are written in, the author's notes — is stated once at the top and is not
repeated here. Where things start is not here either, because a provision is held by its space
(§5, `ModuleSchemas.md` §4). The header's `_notes` are author comments stored as data, because
the JSON parser rejects comment syntax and a wizard round-trip would strip it.

```json
{
  "items": {
    "item_definitions": [
      {
        "id": "small_shield",
        "name": {
          "default": "Small Shield",
          "overrides": [
            { "genre": "SCIENCE_FICTION", "value": "Hand-held Force Field" }
          ]
        },
        "description": {
          "default": "A round buckler of bound planks with a central iron boss.",
          "overrides": [
            { "genre": "SCIENCE_FICTION", "value": "A palm-sized emitter that throws a shimmering disc of light." }
          ]
        },
        "economy": { "cost": 15, "weight": 3, "resale_value": 7 },
        "skill_gate": {
          "skill": "Melee Combat",
          "required_level": { "raw": "0D", "backend": 0 }
        },
        "aspects": {
          "weapon": {
            "damage": { "raw": "STR+1D", "backend": null },
            "damage_modifier": 0,
            "range": { "type": "melee" }
          },
          "equip": {
            "slot": "hand",
            "defense": { "raw": "+1D+2", "backend": null }
          }
        }
      },
      {
        "id": "quiver",
        "name": { "default": "Quiver" },
        "description": { "default": "A leather tube with a strap." },
        "aspects": { "container": { "slots": 20 } }
      },
      {
        "id": "arrow",
        "name": { "default": "Arrow" },
        "stackable": true,
        "aspects": {
          "weapon": {
            "damage": { "raw": "1D", "backend": null },
            "range": { "type": "ranged", "max_range": 100 }
          }
        }
      },
      {
        "id": "healing_potion",
        "name": {
          "default": "Healing Potion",
          "overrides": [ { "genre": "SCIENCE_FICTION", "value": "Stimpack" } ]
        },
        "description": {
          "default": "A stoppered clay flask of green liquid.",
          "overrides": [ { "genre": "SCIENCE_FICTION", "value": "A sealed ampoule of amber fluid." } ]
        },
        "stackable": true,
        "uses": [
          {
            "id": "drink",
            "resolution": { "kind": "auto" },
            "description": {
              "success": {
                "default": "You quaff the potion; the wounds close.",
                "overrides": [ { "genre": "SCIENCE_FICTION", "value": "You press the injector; the pain recedes." } ]
              },
              "empty": {
                "default": "Your last flask is gone.",
                "overrides": [ { "genre": "SCIENCE_FICTION", "value": "Your last ampoule is spent." } ]
              }
            },
            "consumes": { "quantity": 1 },
            "effect": {
              "stats": ["Health"],
              "amount": { "raw": "+1D", "backend": null }
            }
          },
          {
            "id": "throw",
            "resolution": { "kind": "check", "skill": "Ranged Combat", "modifier": 0 },
            "description": {
              "success": {
                "default": "The flask shatters; the acid hisses over the bandit.",
                "overrides": [ { "genre": "SCIENCE_FICTION", "value": "The ampoule cracks; the acid hisses over the raider." } ]
              },
              "failure": {
                "default": "The flask sails past and bursts against the wall.",
                "overrides": [ { "genre": "SCIENCE_FICTION", "value": "The ampoule sails past and bursts against the bulkhead." } ]
              },
              "empty": {
                "default": "Your last flask is gone.",
                "overrides": [ { "genre": "SCIENCE_FICTION", "value": "Your last ampoule is spent." } ]
              }
            },
            "consumes": { "quantity": 1 },
            "effect": {
              "stats": ["Health"],
              "amount": { "raw": "-1D", "backend": null }
            }
          }
        ]
      },
      {
        "id": "scroll_of_warding",
        "name": { "default": "Scroll of Warding" },
        "description": { "default": "A brittle roll of vellum covered in close-written runes." },
        "stackable": true,
        "skill_gate": {
          "skill": "Lore",
          "required_level": { "raw": "2D", "backend": null },
          "refusal": {
            "default": "The runes swim before your eyes; you cannot make them out.",
            "overrides": [
              { "genre": "SCIENCE_FICTION", "value": "The data-slate's cipher refuses your credentials." }
            ]
          }
        },
        "uses": [
          {
            "id": "read",
            "resolution": { "kind": "auto" },
            "description": {
              "success": {
                "default": "The runes flare and a ward settles over you.",
                "overrides": [ { "genre": "SCIENCE_FICTION", "value": "The slate chirps and a shimmer settles over you." } ]
              },
              "empty": {
                "default": "The vellum crumbles as the last ward is spent.",
                "overrides": [ { "genre": "SCIENCE_FICTION", "value": "The slate's cell gutters and goes dark." } ]
              }
            },
            "consumes": { "quantity": 1 },
            "effect": {
              "stats": ["Defense"],
              "amount": { "raw": "+1D", "backend": null }
            }
          }
        ]
      }
    ]
  }
}
```

What the example is showing:

- `name` and `description` share the same `{default, overrides[]}` shape, so a genre can
  replace either independently. Per-field inheritance is the trade-off noted in §7.
- One `system` for the whole file, and units follow from it: the arrow's `max_range` is 100
  metres because the system is D6, not feet.
- `stackable` sits on the definition, because it governs what instances may do — split,
  merge, count — rather than being an aspect.
- `uses` is a list even for a one-use item, so adding a second use later does not change the
  shape of the record.
- A use carries up to three messages — `success`, `failure`, `empty` — each genre-mapped on
  its own. `drink` has no `failure`, because a potion cannot miss; `throw` has all three. An
  absent message means no text was authored for that outcome, which the engine has to fall
  back on somehow.
- `resolution` decides which of those messages can print. `auto` always succeeds — drinking,
  reading — so its `failure` is unreachable. `check` rolls against one of the character's
  capabilities, as `make_player_check()` does. `contested` rolls against a target's capability,
  which is the shape an attack on a monster takes.
- `skill_gate` is a **pre-check, not a roll**: the capability named by `skill` is compared to
  `required_level` before the attempt. Too low, and `refusal` prints — the scroll whose runes
  will not resolve. That message is neither `failure` nor `empty`: the attempt never happened,
  the item is intact, and it is the character that falls short.
- `provisions` are not in this example because they are not part of the items subschema: a
  provision is held by its space, and a placement nests — a quiver containing arrows — so it
  shares the shape a placement has wherever it is held (`ModuleSchemas.md` §4). That nesting is
  the concrete reason the module document is JSON rather than the XML, whose `Space` carries one
  flat list of tags.
- `backend` is null rather than guessed. If the *ability* formula were reused, a `3D+1`
  sword would become 60 — 60 damage against a 0–100 Health pool, which is the argument for a
  separate damage scale (#122). Note also that D6 weapon damage is often `STR+1D`:
  attribute plus dice, which `FUNC_1()` cannot parse because it slices on `D` and `+`.
- `module` is a proposed key pending #129, since module files cannot declare an id yet. Under
  the direction in §9 it is redundant: the document is already inside the module it names.

**Uses.** Each `uses[]` entry stands on its own: its own verb id, resolution, use
descriptions, cost and effect, so the potion heals when drunk and burns when thrown, and a wand
could carry two spells. The wireframe's single *Used Desc* and *Use(s)* are the one-entry,
one-message case, not a different mechanism. Each message is `{default, overrides[]}` like the
item's own description, because the text names the thing being used. A click resolves in a fixed
order: the item-wide `skill_gate`, then the use's own, both refusing without a roll; then
availability, which prints `empty`; then `resolution`, which either succeeds outright or rolls
and picks `success` or `failure`. `empty` is not an outcome at all — it is the text for a use
that cannot be attempted for want of the item; `refusal` is the same for want of the character.
What a use entry still does not say is who a `contested` use targets, what happens to the charge
when the attempt fails, and whether recharging or unloaded states get their own message — §11
questions 15, 16, 19 and 20.

**A use that is the thing's own last.** A cost is written one of two ways. An object draws on
what the thing holds — `{ "charges": 1 }` from a pool, `{ "quantity": 1 }` from a stack, which
is how all three uses in the example above pay. `true` instead spends the thing itself:

```json
{
  "id": "draught_of_iron",
  "name": { "default": "Draught of Iron" },
  "uses": [
    {
      "id": "drink",
      "resolution": { "kind": "auto" },
      "description": { "success": { "default": "You drink it down; your limbs go hard and certain." } },
      "consumes": true,
      "effect": { "stats": ["Defense"], "amount": { "raw": "+2", "backend": null } }
    }
  ]
}
```

A definition written that way needs neither `stackable` nor `charges`, which is the point of
the form: what the thing **is** runs out, not what it holds. Its `empty` message is unreachable
for the same reason — the character is never left holding the thing at zero, they have simply
stopped holding it, so the use is not offered rather than refused for want of the item. This is
what the converter writes for a potion the source shipped inside something (§5;
`nwn_to_module.py`, `VERBS_BY_KIND`): a stocked NWN potion carries no box of its own, because a
placement's boxes belong to the area object, and no blueprint that could state a verb — the
resref names the kind of thing it is, and drinking it is its last. `false` is not a cost; a use
that costs nothing leaves the field out, and the validator refuses `false` rather than reading
it as a cost.

**Per-use gates.** A use may carry its own `skill_gate`, in the same shape as the item's. A
wand could be held by anyone and cast by few:

```json
{
  "uses": [
    {
      "id": "zap",
      "skill_gate": {
        "skill": "Arcana",
        "required_level": { "raw": "2D", "backend": null },
        "refusal": { "default": "The wand sputters; the word will not come." }
      },
      "resolution": { "kind": "check", "skill": "Arcana", "modifier": 0 }
    },
    {
      "id": "throw",
      "resolution": { "kind": "contested" }
    }
  ]
}
```

The wand carries no item-wide gate, so `throw` is always offered. `zap` is offered and refused
until `Arcana` is high enough, which is what a soft gate buys: the player learns what they are
missing. The gate's `skill` and the resolution's need not be the same — `Arcana` says whether
the word is available, `Dexterity` could decide whether the gesture lands.

**Uses versus inventory verbs.** `uses[]` holds what the item offers — drink, throw, zap,
read. `drop`, `take`, `equip`, `give` and `sell` are not among them: they apply to every item,
they need quantity and container semantics (drop one arrow or the whole quiver), and they
belong to the inventory model in #126. An item vetoes them through an aspect — `aspects.plot`
says a plot item cannot be sold or dropped — but it does not define them. Nothing in the MVP
defines any of those verbs today: the module actions are `ShowText`, `ChangeLocation`,
`TestAbilityCheck`, `AbilityCheck_Conditional`, `TestDieRollAction`, `StartSimpleConflict` and
`StartExtendedConflict`, and the typed commands are `Go`, `Wait`, `Talk`, `Examine` and
`Scream` (§12).

## 9. Where an item lives, and how it reaches a module

*As the schema stands:* definitions live in the module document's `items` subschema, and a
provision is held by the space it starts in (`ModuleSchemas.md` §4). The toolset writes that
document — the frame opens it and the items wizard edits its items section — and a companion
items file begun before the module document held the items is read as one and written back in
the module shape. The module XML is unchanged. The paragraphs below record why the items first
moved to a JSON file of their own, and the one-file direction at the end of the section is now
the schema's own shape.

Why a separate items file rather than the module XML:

- The module format is flat (`Region → Location → Space → Id/Start/Action/A_Params/Text/
  Option_Labels_n/Option_GoTos_n`) and `Game.gd`'s `loadGameNode()` ignores unknown tags,
  while definitions and provisions nest — a quiver holding arrows, a use holding an effect.
  JSON expresses that shape; adding it to the XML would mean new elements *and* parser and
  wizard changes, and the wizard's parser already fails to capture text inside elements it
  does not know (master `module_creation_wizard.gd:265`).
- The game already reads JSON libraries (`GAL_test.json`, `GSP_test.json`), and the toolset
  already writes JSON (the genre substitution wizard). An items file fits both ends with no
  format migration.
- A separate file can carry `_note` keys, which are data and survive a wizard round trip;
  comments written as syntax would not (Godot's parser rejects them — see §8).
- The round trip is lossless for everything the form does not draw. An item the wizard opens
  keeps every key it has no widget for — the `system` it was authored with before the file
  stated one (§6), a `scripts` aspect, a charge pool's `recharge` and `reload`, a key this build
  of the schema does not know — because the editor merges the form onto the record it loaded
  rather than building a new one from the widgets. Only the fields the author actually touched
  are rewritten. Every field the schema registers has a widget (the three above excepted, whose
  meaning nothing in the repo can yet say): see §11's own row on it.

What the module side still needs:

- **Nothing new to load the module** if provisions are applied from the spaces at module load.
- **A trigger to grant or remove at run time.** No schema change: `<Action>` and `A_Params`
  are free-form strings, and the loader already accumulates repeated `A_Params` into
  `locale_action_params`. So `<Action>GiveThing</Action><A_Params>one_ring</A_Params>` is
  valid against the existing format — and is implemented: the game dispatches `GiveThing` to put
  a thing definition in the character's hands, the document checks its one parameter, and the
  toolset's action row offers it (`ModuleSchemas.md` §2, `ScriptsAndState.md` §11). `RemoveItem`
  needs the same branch and has none.
- **A pairing check.** The items file declares `module`, and since `ccady/120-item-creation-wizard`
  the wizard derives it from the file's name — `Module_Demo_003_Loc_items.json` belongs to
  `Module_Demo_003_Loc` — so the two cannot drift apart in the toolset. The loader can then
  verify the file it is opening is the one it expects. A missing items file should fail loudly
  rather than run with no items — #113 was exactly this class of silent absence.

Instances, inventories and current placement belong to the save (#127), never to the module
document. A shared catalogue for items common to several modules can sit beside the `items`
subschema later, resolved local-first; the per-module catalogue is the first step. The database
remains a later backend, not the initial format.

**The direction, now the schema's shape: one file per module.** The module definition is a
single JSON document with its regions and its items inside it, and its two subschemas are
`regions` and `items`. A provision is not a section of it at the top: it is held by the space it
starts in (§5, `ModuleSchemas.md` §4). None of the pairing machinery above is needed — no
base-name convention to keep in step and no companion that can go missing — while the module id
stays a key at the top of the document, derived from its name in the toolset, since #129 wants
the module to declare one. The companion items file is how the items were written before this,
and a file in that shape is read as the module document it becomes — not built on as though it
were still the destination.

The toolset's own code was written for this: `ItemDocument` takes its path from the caller,
and its header says the document "can later live inside a module JSON without changing the
callers". The game now reads the document by default through `gamePlay/ModuleDocument.gd`,
which `Game.gd`'s `runJSON_NodeBuilder()` calls, with the XML builder kept as the fallback for
modules written in XML. The old flat `_userFiles/Module_Demo_001.json` is no longer referenced:
it is the old `Node_<id>` map and does not parse as written.

The reasons above for a separate file are reasons against **XML**, not against one file: the
flat tag format, definitions nesting, and `_notes` surviving a round trip are all satisfied by
a JSON module. So the parts of #129 that assume the companion file go with it — a pairing that
fails loudly — while the module id itself is wanted either way.

What getting there costs: the module wizard reads XML and writes nothing at all, so a JSON
module needs a writer and a module model that is not the XML-shaped dictionary it walks today;
the existing XML modules need converting (done for `Module_Demo_003_Loc` — see
`ModuleSchemas.md` §5); and one file means the module wizard's `regions` and the items wizard's
`items` are two writers on one document, which the section ownership above is already built for.

## 10. Schema shape

The genre-substitution prototype is item-centric and already carries the tuple list:
`Item(primaryKey, baseName)` + `Collection(primaryKey, itemID, genreName, itemAlias)`.

`GenreDatabaseSchemas.md` in this folder cannot express per-genre names as written:
`items(item_id, name)` holds one name, `synonyms(item_id, synonym)` has no genre column, and
`items_genres(item_id, genre_id)` links item to genre without a name. Normalising:

```sql
items(id, stackable, ...)                            -- id and the aspects; the module carries the system
modules(module_id, system, ...)                      -- one system per module (§6)
item_names(item_id, genre, name, description, refusal)-- default row has genre NULL
item_uses(item_id, use_id, resolution, effect_stats, effect_amount, consumes)
item_use_messages(item_id, use_id, outcome, genre, text) -- outcome: success | failure | empty
provisions(module_id, holder, item_id, quantity, parent_item_id) -- holder is a space
```

`provisions` is a relation rather than a column, and it is kept with its holder (§5): here the
holder is a space, and in time it is a placed container or a character's starting kit. Its
`parent_item_id` lets one provision nest inside a container provision — the quiver holding
arrows. `item_uses` is a child table
because a use is a small record of its own. `synonyms` becomes `item_names`; `items_genres`
collapses, because a name row already carries its genre — "an item belongs to several genres"
means "it has a name in several genres". No notation table is needed under §6: the raw
notation and the backend value live on the item, in its one system. If per-system variants are
ever wanted, they become `item_variants(id, system, ...)`, not per-field lists.

`item_schema.json`, beside this note, is the items subschema's field set above as data: one row
per field with its shape, the consumers that interpret it (`loader`, `engine`, `wizard`), whether
a consumer exists in the checked-in code today or is only planned, the issue that owes it, and
the example that demonstrates it. The module document's own rows — the header, `regions`, the
spaces and the provisions they hold — are `module_schema.json`, described in
`ModuleSchemas.md`. No code loads either file yet, so the shapes in `ItemDocument.gd` and the
rows here are kept in step by hand; `ItemDocument.gd` stamps `module-schema-draft-1` into the
module document it writes.

## 11. Open questions

| # | question | issue |
| --- | --- | --- |
| 1 | Accept the per-module items document and the `GrantItem` / `RemoveItem` action triggers proposed in §9 — the document as a companion file now, and as sections of the module document under the direction in §9. | #120 |
| 2 | What is the canonical damage (and defence) value, per system? | #122 |
| 3 | Does `equip.slot` replace both `Is Equippable?` and `Is Wearable?`, or is there a real distinction? | #120 |
| 4 | Is `skill_gate.required_level` a hard gate or a penalty below threshold? A `refusal` message implies a soft gate — the use is offered and then refused, not hidden — but the wizard could do either. And what is compared: the capability's `score`, or `score + modifier` as `make_player_check()` does? | #120 |
| 5 | `container.slots` — capacity of the container, or slots the item occupies? | #120 |
| 6 | What is a "script" in `Script(s) To Attach`? Nothing in the repo uses the term. Until one is answered, `aspects.scripts` stays **held**: no form draws it and it is written back exactly as the file had it (row 26), which is also true of a charge pool's `recharge` and `reload`. | #120 |
| 7 | While-equipped effects: which items apply passively (armour, stat bonuses), and how are they reverted on unequip? Needs the pass that does not exist. | #128 |
| 8 | Currency and units for `economy`; can cost be converted between systems at all? | #120 |
| 9 | What does a non-percentile character lose? `Health` exists only for `BCIRPG_PERCENTILE`. | #122 |
| 10 | Is a coin an item here, or is currency its own concept (stackable, denomination)? | #120 |
| 11 | ~~Rename `OPEND6_FANTASY` → `OPEND6` before anything keys off the system id.~~ Done: the id is `OPEND6` in the game's `GAMES` list, its defaults and its converter file. | #121 |
| 12 | Is one item per `id` enough (converted when the running system differs), or are hand-authored per-system variants needed? Currently one is enough, because nothing converts items at play. | #120 |
| 13 | `GAMES` has no editor in the toolset and can list systems with no converter. Should the wizard validate the system, or is the toolset out of scope for systems? | #120 |
| 14 | ~~Does the MVP need an inventory at all, or do items stay as character-sheet capabilities? Nothing in play can hold or use one today (§12).~~ Done: it needs one. A play materialises the module's provisions into instances as it begins, the character holds a list of them, and the room's Inventory page takes, wears, uses and drops what is held (§12, `gamePlay/Game.gd`). The sheet still carries capabilities of its own — an imported item is flattened into one — while what a *worn* thing is worth is derived beside the sheet and never written into it (`ItemProjection`). The character file is not written back yet. | #120, #125 |
| 15 | Should a use entry carry its own requirements and target? A per-use `skill_gate` is now proposed for the requirement half; who a `contested` use rolls against is still unspecified. | #120 |
| 16 | `empty` is the message for a use that cannot be attempted. Does it cover only exhaustion, or also still-recharging and unloaded states — and does each want its own message? A use written `consumes: true` never reaches it (§8): the thing is gone rather than held at zero, so the use stops being offered instead. | #128 |
| 17 | ~~When do provisions materialise into instances: module load, first entry to the space, or first interaction? The save has to record which have (#127).~~ Done: when a game begins. `Game._materialise_provisions()` walks every space of the loaded module once, from `begin_new_game`, and a game resumed from a save does not come here at all — the save's `instances` is the truth for it, which is #127's record being the save's own list rather than a flag per space, and is also what stops a provision materialising twice. Nothing materialises later, so a thing a space gains mid-play has no way to appear yet: that is the `GrantItem` action's door (§1). | #125, #127 |
| 18 | A per-module items file duplicates items used by several modules (arrow, coin). Add a shared catalogue resolved local-first, or accept the duplication? Under one file per module this becomes the only remaining reference between files, so it is the question the direction does not answer. | #120 |
| 19 | Does a failed use consume its charge or quantity — a thrown flask that misses is still gone, while a wand that fails may keep its charge — and does the effect scale with the roll margin? | #122, #128 |
| 20 | A `check` maps onto `make_player_check()`, which rolls d100 and compares roll-under to `score + modifier`; a `contested` use would need `contested_roll()`, which is d20 and margin-based and lives inside the conflict system. Nothing outside a conflict uses the second. Does the item's `system` choose the resolver — and should `to_beat`, never passed by any caller and inverted relative to the other branch, be repaired or dropped? | #122 |
| 21 | Which operations are item verbs and which are inventory verbs? `drop`, `take`, `equip`, `give` and `sell` apply to every item, need quantity and container semantics, and belong to #126; an item vetoes them through aspects. | #126 |
| 22 | A single-file module is written by two wizards: regions and locations by the module wizard, `item_definitions` by the items wizard. Section ownership rebases them (§9), but the module wizard's parser is XML-shaped and read-only — what has to be built before both can write one JSON module? Which parts of #129 survive the direction, and which go with the companion file? | #120, #129 |
| 23 | Converting the existing modules: `Module_Demo_002.xml` and `Module_Demo_003_Loc.xml` to the one-file shape `Module_Demo_001.json` already has. A scripted migration, or hand-authored? The flat XML tags (`Option_Labels_001`, repeated `Location`) and the JSON module's arrays (`Option_Labels`, spaces keyed by node id) are not the same shape. | #120 |
| 24 | `equip.slot` says where an item goes, never how many go there. Two hands, ten fingers, two feet and one head are the wearer's — a creature with none has none — so do counts live as a capacity per slot on the character, and what does an item that fills two places (a two-handed sword, a robe) say: a count on the item, or a list of slots? | #126 |
| 25 | **Decided: the catalogue is edited as one list; a definition is edited as a node of that tree, never through a placement.** A definition is one record of the module's `items` array, so the window that opens on the file owns that whole section: `ItemDocument.write_path` merges by section and refuses a section changed by another writer (§9), and what keeps that true is the session the window owns — the tree, the file it was read from, the revision, the mark and the save are `middleware/items/ItemSession.gd`, which declares the sections the tree changed by diffing it against the document **as it was read**. Declaring the tree against a copy of itself instead names the header fields and never `items`, and a save on a moved file then takes the other writer's sections and drops this run's edit without a word: the section a save claims has to be worked out from what the file held, not from what the tree has become. A window opened on one node is a different thing from a window owning a section: **on the items side** it is handed the session, loads that node from the tree, and **merges its result back into the tree when it closes** — so it never writes the file and never holds a copy of a section. The merge is a replace of that node's subtree, which is total because a node's pane writes its own fields and its child list and nothing a child owns (`ModuleEditor.md` §8 q14), so two windows on two different nodes cannot collide and two on the same node is answered by the window's key rather than by a rule about who saves. One node is on the form at a time and the session holds the edits to the rest, all written by the one Save; a node that is gone when its window closes — removed in the list, or a reload that pulled another file — is asked about rather than silently re-added or silently dropped. The module tree's item row opens the window on that item alone (`screens/wizards/item_creation/item_description.gd`), keyed by the tag so a second double-click raises the window rather than stacking one, and raises no items window beside it — a row is a way in rather than a claim on the file. The item window is then the same pair's first half one noun over from the creature window: when no window holds the file it reads the file itself, joins the session when one is held (a section window opened later joins that same session rather than reading over it), holds the session for the run, and the app's File > Save writes the items section through the same session save the items window uses. The creatures side is the same pair one noun over — the creatures window (`screens/creatures_editor`) is `creatures`'s list, and the window on a person (`screens/creature_editor`) is where that record is typed — and its creature row opens only that window too, reading the file itself and saving the creatures section the same way. A close never writes: it merges into the session's tree, and the frame keeps that session for the run (`ItemSession.hold`), so what a window merged on its way out is still the file's tree when another window opens it, or when choosing a module or quitting writes it. A Save is a save of the module in memory, so it first asks every open window to keep what it still holds and merges all of them into the one tree (`ItemSession.merge_open_windows`) before validating and writing; the section window still puts the node windows it opened away when it goes, since they were opened from its list. Choosing another module or leaving the app writes every file the run holds — the same merge, then each held session's own validation and save (`ItemSession.flush`) — and a change the rules refuse is not written: the transition is not made *by itself*, since the refusal is put to the author as a question — quitting or opening another module names what would not go and offers to leave without it, and answering Stay is the work still being there for an explicit Save — so a fault that cannot be fixed, another writer's section above all, no longer holds the author in the app, while a fault the file already had is reported rather than keeping the author from leaving the module. A module change then closes the windows open on the module it leaves, since they are windows on a file that is no longer current; the module tree is the frame's own window and follows the module in place. The module tree is one window on that same instance: when a session is held it draws the in-memory tree and redraws on each commit, so a change in any window is a change in all of them. Which window loses nothing on a close is a different flag in each: the session's mark is unwritten work in the tree, while what a node window holds is typing the tree has not been given (its `draft`), which is why a close asks about that and not about the mark. Inside the editors the levels follow §5's own shapes: the items window is the section's child list and nothing else — add, remove, select — while a record is typed in its own window and nowhere else, which is why Add makes the record and opens that window at once; and the fields that belong to the file rather than to any item — module, system, notes — are the module window's (`screens/module_editor`), a window on the header rather than on `items` that joins the same session, so one tree is written by the File menu's Save wherever the author is standing; that window also carries the way on to what the module holds — the Module Tree's own row opens it, and its three buttons open or raise the items, creatures and regions editors beside it, each joining the same session — so the module is navigated from its own window as well as from the View menu. A child earns a pane of its own when it can hold children of its own; a `use`, an `option` and a genre override never nest, so they stay rows of the form they appear in. And since a placement is a relation held by its holder, no pane that shows a container's `contents` writes the definition behind it: that is what "the definition holds no placements, and the catalogue knows nothing about places" means read from the editor's side. | #120, #125 |
| 26 | **Decided: every field the schema registers is drawn by the form that owns it.** A field a document may state is a field an author may set, unless the registry itself says no editor reads it or nobody can yet say what it means. The audit that settled this listed the fields the shipped module carries whole no window could change, and each was left out for a reason that had stopped being true: `stackable`, `aspects.plot`, both `skill_gate`s, `uses[].resolution`, the failure and empty messages and the per-genre text behind all three, `uses[].consumes.quantity`, `weapon.damage.backend`, `range.type` beyond `ranged`, and a creature's `description.overrides[]`. Three kinds of field are not drawn, and each is deliberate. **Meaning undefined** — `aspects.scripts`, `charges.recharge`, `charges.reload`, which nothing in the repo can define, so they are held and written back exactly as the file had them rather than given a widget that would invent a meaning. **Nobody's field** — `version`, which is the writer's own stamp on the file and is shown read-only in the module window the way `module` is, and a creature's `fight.as_written`, which is the converter's receipt for its own restatement and is shown read-only for the same reason. **Unit open** — `economy.*`, `effect.duration` and a damage backend are authored now as plain numbers, because a spinner takes a number without deciding what the number means; the unit questions in q2 and q8 stay open. So the two registries move the four unit-open rows from `deferred` to `planned` — a status records whether a consumer is built, not whether the unit is settled — and `module_schema.json` gains the `occupants[].hidden` row it was missing, which module 004 demonstrates and the module window draws. | #120, #122 |
| 27 | **Decided: whether a thing is a player's to pick up at all is stated on the definition, as `aspects.takeable`.** Takeability is an inherent property of the kind, not of one placement: a kind no one may pick up in this module is not a thing of the hand in another, so the answer belongs beside the other aspects ("the bag of what a thing is"; `equip` is the precedent for reading a fact off the placements and writing it on the definition), and the source's own line between an item and a placeable is what the converter reads to write it. The name is `takeable`, the word the provision and the instance already use, rather than `carryable`: one fact, one word, and "carry" already names the state after taking. The three economy rows hang on it — a chest or a barrel has no price, no weight and nothing to resell — so they are drawn greyed without it and refused beside it. The two answers are the one question at two reaches rather than a fallback the game reads: a provision's `takeable` is the nearer word about that one copy and stays what a room reads (`ModuleSchemas.md` §4), while the kind's is what says whether the placement could have been stateable at all — and what the form shows. | #120, #126 |
| 28 | **Decided: the module's numbers are written in the play's percentile BCIRPG units.** A level's `backend` is not the source's number restated by a formula but the number the play reads, on the play's own scale — which is already how `fight.caps` (45 + 10 × a d20 modifier) and `equip.defense.backend` (ten percentile points to a point of the twenty-sided roll) are written. For a use's effect that scale is the 0–100 Health pool `health_max()` bounds, and the source's healing hit points are carried as points of it one for one — Cure Light Wounds' `1D8+5` as 10, Cure Moderate Wounds' `2D8+10` as 19, Heal's whole pool as 100 — with the source's own notation kept in `raw`. The converter reads them off the source's `Cast Spell` property (`nwn_to_module.py`, `HEALING_BY_SPELL`); a spell with no row in that table is reported rather than guessed at, and the beer the source ships as a potion is one of those: it lowers a capability — Intelligence, `IN` among the play's thirteen — rather than healing one, and only for a while, a decrease neither sayable by the play's single Health effect nor undoable by anything that measures time (q29), so only its words are carried (q30). The leftover `#122` question — a die where a flat number is needed — is unchanged for damage and defence; a healing amount is a pool, which the play reads as a plain number of points. | #122, #128 |
| 29 | A temporary effect needs a passage of time. The beer the source ships as a potion lowers Intelligence for a while: the play keeps `IN` among its thirteen capabilities and resolves no effect but Health (`Game._apply_use`), and it measures no time at all — so even an applied decrease would have no moment to be undone, and nothing today knows how or when to restore it. `uses[].effect.duration` is already authored as a level; when the play has a clock, a use's effect can be applied and reverted after its duration, and the beer's effect joins its words in the converter's reading. | #128, #120 |
| 30 | **Decided: a potion says what drinking it feels like, in the tool's own words.** Every use has a `success` message and the game says it when the use comes off; the source states none for a potion — its blueprint's words are about the bottle, and the line the engine speaks when one is drunk is the base game's (the beer's impact script reads strref 10499, `*Burp*`, out of the shared text table) — so the converter writes the words itself, the way it writes the `drink` verb, one plain sentence per spell in `SAID_BY_SPELL` that an author may change on the card: Cure Light Wounds `You feel healthier.`, Cure Moderate Wounds `You feel much better.`, Heal `You feel whole again.`, and the beer `You feel woozy.` — said though that potion's decrease is not carried, because the words are what a player meets and the effect waits on a clock (q29). The message is said on use only. What a thing *is* the converter keeps to the bottle: it gives each potion a line of what it looks like (`LOOK_BY_SPELL`) — a cloudy green draught, a clear blue one, a golden one warm to the touch, a foaming mug of dark ale — and never what it does, so a player learns the effect by drinking, while the name stays the source's `a potion`, the real ones living in the base game's data a conversion is not given. That look is written only where the definition has no description of its own; a module that wants a player to know what a thing does before it is used says so in a name or description, which is the author's writing to add. | #128 |

## 12. The runtime inventory

The wizard produces item *definitions*; the game now makes *instances* from the provisions a
module places and lets a character carry, use, wear and drop them. What exists, and what is
still missing, is what "done" means for #120.

From the current MVP (`Phase2/MVP/Game/bcirpg_game_mvp_2024_0831A`):

- **Materialising.** `Game._materialise_provisions()` runs once from `begin_new_game` and gives
  every provision of every space an instance: one per provision, the whole stack under
  `quantity`, and a container's own `contents` become instances lying in the container's
  instance rather than in the room. A game resumed from a save does not come here — what its
  save lists is the truth — which is also what stops a provision materialising twice.
- **Carrying.** `PlayerCharacter.pc.inventory` is the character's list, the field the character
  document already had and `GameSave` already wrote, and one pair of functions owns the move:
  `Game._take_record` lifts a record out of the list it lay in, `Game._carried_record` moves it
  onto the character (its `placement` comes off, because the character is the container it lies
  in, and it gains the `id` and the copy of its definition nothing addressed it by while it lay in
  a chest), and
  `Game._placed_record` puts it down in a room with `takeable` written on it, so what is put
  down can be picked up again. An instance is never in both lists.
- **Reading a carried thing, which is §5's Portability in code.** The definition a record is read
  by is `Game._definition_of(record)`: the module's own record for its `definition_id`, with the
  record's `snapshot` laid over it. Every reader of a thing takes its definition from there —
  `Game._definitions_for(holder)` hands `ModuleText` and `ItemProjection` the module's items with
  that holder's own records' copies winning — so a thing standing in a room still reads the module
  exactly as it did, and a thing picked up reads the copy it took with it: the same thing would
  read the same in a module that has never heard of it. Nothing in either reader's signature
  changed to allow this, which is the point of doing it as one map.
- **A thing the character wrote for themselves.** `inventory` may hold an instance that names no
  module: `source_module` absent (which `gamePlay/ItemInstance.gd` allows of a carried entry and
  of a world placement never), `definition_id` the thing's own id — its name made safe the way a
  character's is — and `snapshot` the whole definition, so the thing *is* the record and the id is
  only how it is addressed. Validated by the module's own validator
  (`ModuleDocument.validate_item_definition`), so a thing a player wrote for themselves is held to
  exactly what §4 registers. That is what lets a character start a game with armour, a weapon and
  a potion, and with things the module they are playing has never heard of
  (`CharacterSchema.md`).
- **A page in the room.** The room offers **Inventory** where anything is carried, and
  `Game.show_inventory()` draws it as a container's page is drawn — a line per carried thing
  through `ModuleText.what_lines`, each a button, with the same way back. It is drawn with the
  room's own options, so Tab and Enter alone reach it. Pressing a line opens the thing's own
  page: its description, the definition's own uses by their verb id, and the verbs the holder
  allows — Equip/Unequip where the definition carries an `equip` aspect, Drop always. A thing
  standing in a room offers Take where the module says `takeable`, and a container's page offers
  it per line, so a chest can be emptied a stack at a time.
- **A use does something.** `Game._use`. A use whose `resolution` is `auto` applies
  `effect.stats[]` + `effect.amount` (Health no further than the sheet's own value,
  `health_max()`) and pays what it costs: `charges_current` down from the definition's
  `charges.max`, the use's own `empty` words where the pool has not got it, and the thing gone
  where the pool empties. A cost written `true` is the thing's own last instead (§8), and needs
  no pool at all: the instance comes off the character, so a definition written that way needs
  neither `charges` nor `stackable` — which is what the converter writes for a potion it met
  inside a chest. A use this game cannot resolve yet — `check` or `contested`, a cost in units
  of a stack, an effect on a stat this play-through keeps nothing of — is said rather than
  pretended (#128's tail, #126).
- **The projection.** `gamePlay/ItemProjection.gd` is §5's fifth layer in code: the
  capabilities a *worn* thing is worth — worn in a place on the body, which is what `equip` names,
  so a definition with no `equip` aspect is a thing nothing can put on and projects nothing however
  its record reads — derived on demand and written nowhere. A `weapon` aspect
  projects a capability carrying `attack` (the character supplies its `score`, from the
  definition's `skill_gate.skill`; `weapon.damage_modifier` is its `modifier`) and an `equip`
  aspect one carrying `defend`, named `<id>_defense`. `PcConflictStats` reads the sheet **and**
  the projections, and the two numbers a fight rolls are `attack_percent()` — the character's
  `ST` plus what they hold — and `defence_percent()` — their `AG` plus everything carrying
  `defend`, which is the very tally `set_defense()` derives; `ExtendedConflict` rolls those two
  at the sites it always rolled. Nothing is written into `player_capabilities`: a shield's bonus
  that reached the sheet would be persisted by the next save and would outlive the shield.
- **The save.** `GameSave` is unchanged: its `instances` holds the world's placements and the
  character block holds the sheet and the inventory, so a save carries everything a play
  changed, the worn flag and the charges spent included. The character **file** is not written —
  a play borrows it (`CharacterSchema.md`), so "export the updated character" is, for now, the
  save (#126's second half).

- **The character editor authors one.** A character's own things are written where the character
  is: `Screens/CharacterEditor`'s **Items** section holds one `UserInterface/ItemPanel` per thing,
  filled from a carried record and read back as one, drawing the item schema's own fields — the
  name and description with a row per genre, the four aspects the game reads, the uses — and
  holding what it does not draw exactly as the record had it (q26's merge, one form over). So the
  schema has two authors and one shape, and nothing has to be kept in step by hand: a character's
  thing is the copy it holds, and modgod goes on editing definitions where they live. Tests:
  `test_scripts/character_editor_test.gd`.

What is still missing:

- **No play writes the character back.** A thing picked up in a game lives in that save until the
  write-back lands, so the file a play borrowed is not the file the next play begins from
  (`CharacterSchema.md`).

- **No module action removes one.** `GiveThing` grants one — a space's arrival hands the play a
  thing definition the module holds (`ScriptsAndState.md` §11), which is how a converted module
  closes a chain the source's own words describe and its scripts never wired — and `RemoveItem`
  is unwritten; §1's materialisation door is where it lands.
- **The damage and defence scales** (#122). A fight's damage is `2 + margin/5`
  (`ExtendedConflict`) whatever is carried: an item changes whether you are hit, not how hard,
  and `weapon.damage` is not read at all. The two numbers that *are* read are levels whose
  `backend` the author entered by hand or left null (§6), and a level with no backend
  contributes nothing rather than whatever `int()` makes of the dice
  (`ItemProjection.level_number`).
- **`check` and `contested` uses**, and a use gated by a skill — #128's tail.
- **Splitting a stack**, containers inside a carried container, weight and capacity, and the
  recharge and reload states of `empty` (q16).
- **One thing to a slot.** `Game._can_equip` asks whether the definition carries an `equip`
  aspect and nothing about how many things a place holds (q24), so two rings are both worn on
  the fingers.

Structures that look like an inventory but are not: `Phase2/Archive/Databases/
TempFolderForDatabases/player.db` (`Actor(..., items INTEGER, gold INTEGER)` — a count, in an
archived sandbox) and `_toArchive/ImportCharacter_Legacy.gd`, which once had
`pSingleton.weapon` and `pSingleton.armor` fields. An imported item is still flattened into a
capability with its score baked into the sheet: carrying a thing and being one are two different
models, and only the first is implemented. `Capability.tscn` is the form that creates such a
capability by hand.

## 13. What the runtime reads today

`name`, `score`, `modifier` and `defend` are consumed by gameplay, as they always were:

- `PcConflictStats.get_percent()` → `score + modifier`
- `attack_percent()` and `defence_percent()` (§12) → the same line over two views: the character's
  `ST` plus `score + modifier` of every projected capability carrying `attack`, and their `AG`
  plus the same over every capability carrying `defend`. These are the two numbers
  `ExtendedConflict` rolls, and both reduce to the line above when nothing is worn.
- `set_defense()` → sums `score + modifier` over `defend` capabilities
- `set_health()` → derives Health from `CO`
- `AbilityChecks.make_player_check()` → `score + modifier` of one named capability, rolled
  under on a d100 (`game_abilitychecks.gd:31`). It is the nearest existing thing to a use
  `check`, and the only capability read that gates narrative rather than combat.

The item schema's own fields are read beside the sheet now, all of them through an instance
(§12): `weapon.damage_modifier` and `equip.defense.backend` as the two projections, `charges.max`
for the pool an instance starts with, `uses[].effect.stats` + `amount` for what a use does and
`uses[].consumes` for what it costs — `charges` or `quantity` off what the thing holds, or
`true` for a use that is the thing's own last, which takes the instance with it and needs no
pool to run out first (`Game._spend_use`) — `equip` for whether a thing is worn at all,
`skill_gate.skill` for which capability a weapon is used with, `takeable` — the provision's
answer over the definition's — for whether the room offers Take, and `name`, `description`,
`uses[].description` and `uses[].description.empty` as the words.

Nothing reads `weapon.damage`, `range`, `equip.slot`, `impact_*`, `use_range`, `duration`,
`recharge` or `reload`, nor `attack` on a sheet row — the forms write them and the game does not
consume them. Conflict damage is invented on the spot (`SimpleConflict.gd:90`,
`CombatManager.gd:129`), and the rules are fixed to `ConflictManagerD20` regardless of the chosen
system.

The chosen **system** touches play in one place: which sheet is shown and saved (`Game.gd:473`,
the percentile sheet for `BCIRPG_PERCENTILE`, otherwise the output sheet). A character with no
system of its own takes the player's setting when it is read in (`Game.gd:396`), and that
setting is kept in the player's preferences, so it survives a restart. The values a fight needs
— `Health` and the abilities — are derived for every system as a sheet is read in
(`playerCharacterTemplate.ensure_derived`), which is what keeps a fight from starting a character
at 0 HP.

The chosen **genre** is live every turn: `Game.gd:2153` runs
`GAL.genrify(settings.genre_selection, ...)` over every `**/word**` flag in module text.

So the layers that touch play — provision, instance, placement, the two projections, a use and
what it costs — have consumers, and the rest of this schema is still the contract the game has
not started honouring. Every field added here is a commitment, and the ones with no consumer —
`weapon.damage` and `range`, the rest of `equip`, `uses[].resolution` beyond `auto`, `container`,
`scripts` — are the ones worth arguing about before they are written down as final.
