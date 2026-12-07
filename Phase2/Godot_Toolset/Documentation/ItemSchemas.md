# Item definition schema

Design note for how an item is described by the toolset's item creation wizard and stored
for the game to use.

**Status:** proposal, not implemented and not yet agreed. Everything in "Open questions" is
undecided; the parts marked *decided here* are proposals that need sign-off.

Related:

- Issue #120 — add an item creation wizard (this is the design it needs)
- Issue #121 — rename the `OPEND6_FANTASY` game system id to `OPEND6`
- Issue #122 — decide the damage scale across game systems
- `Phase2/Documentation/Wireframes/ItemCreationWizard/` — the wireframe this is derived from
- `Phase2/MVP/Game/bcirpg_game_mvp_2024_0831A/globalScripts/Char_Capability.gd` — the only
  runtime model for anything item-like today
- `Phase2/Godot_Toolset/Documentation/GenreDatabaseSchemas.md` — an earlier, thinner sketch

## 1. Three naming axes

An item has one identity and two kinds of display name. Only the identity is safe as a key.

| axis | field | varies by | example |
| --- | --- | --- | --- |
| Identity | `id` (wireframe: *Item Tag In Toolset/Code*) | nothing | `small_shield` |
| Genre | `names` (wireframe: *Item Name For Genre*) | genre | `Small Shield` / `Hand-held Force Field` |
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
substitution wizard emits the same `GENRES` / `REPLACEMENTS` shape.

**Systems are two lists that can disagree.** The data list is `GSP_test.json`
(`"GAMES":["OPEND6_FANTASY", "BFRPG", "BCIRPG_PERCENTILE"]`, via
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
stored on the item. The system is declared once per item and is not a key.

## 3. Aspects

An item is an identity plus a set of optional **aspects**. An aspect's presence *is* the
boolean — there is no `is_weapon` flag, because "damage dice with no weapon" would then be a
representable state.

```
item
├── id, system
├── names            default + per-genre overrides
├── descriptions     base, used
├── economy          cost, weight, resale_value
├── skill_gate       skill, required_level
├── effect           stats[], amount
├── aspects
│   ├── weapon       damage, damage_modifier, range
│   ├── equip        slot, defense
│   ├── container    slots
│   ├── charges      max, recharge, reload
│   ├── plot         (flag)
│   └── scripts      [ids]
```

This is the wireframe's own layout: each conditional field sits beside the toggle it belongs
to — `Is Weapon?` → *Damage Dice* + *Damage Modifier*, `Is Equippable?` → *Armor Class*,
`Is Ranged?` → *Max Range*, `Is Consumable?` → *Use(s)*, `Is Container?` → *Number Of
Inventory Slots*. The wireframe draws those toggles as radio circles, but they must be
independent checkboxes: a shield is weapon **and** equip, a rifle is weapon **and** ranged, a
backpack is container **and** wearable.

Dependency rules:

| field | requires |
| --- | --- |
| `weapon.damage`, `damage_modifier`, `range` | aspect `weapon` |
| `range.max_range` | `range.type` is `ranged` or `thrown` |
| `equip.defense`, `equip.slot` | aspect `equip` |
| `container.slots` | aspect `container` |
| `charges.max`, `recharge`, `reload` | aspect `charges` |
| `descriptions.used` | aspect `charges` (the wireframe says "only if use count > 0") |
| `skill_gate.required_level` | `skill_gate.skill` is set |

## 4. Field meanings

Wireframe label in brackets where it differs from the field name.

| field | meaning | notes |
| --- | --- | --- |
| `id` | stable machine key | §1 |
| `system` | the game system this item's numbers are written in | §6; drives conversion on save |
| `names.default` | fallback display name | |
| `names.overrides[]` | per-genre name and/or description | §7 |
| `descriptions.base` | catalogue text, [Base Desc] | |
| `descriptions.used` | text shown when the item is used, [Used Desc] | consumables only; likely per use action (§8, question 15) |
| `economy.cost`, `weight`, `resale_value` | metadata | nothing reads these today; currency and units undefined |
| `skill_gate.skill` | character capability consulted to use the item, [Skill Used] | in the backend this is a capability by name, e.g. `Melee Combat`, `Weapons` |
| `skill_gate.required_level` | minimum to use, [Required Skill Level] | semantics undecided: hard gate, or penalty below threshold (§11) |
| `effect.stats[]`, `effect.amount` | stat impact, [(Bonus/Penalty)] + [Affected Stats] | maps to `impact_target` + `impact_amount`; on-use vs while-equipped is undecided, and likely per use action (§8) |
| `weapon.damage` | damage, [Damage Dice] | written in `system` notation (§6) |
| `weapon.damage_modifier` | [Damage Modifier] | |
| `weapon.range.type` | melee / thrown / ranged, [Is Ranged?] | folded into the weapon so a potion cannot be ranged |
| `weapon.range.max_range` | [Max Range] | backend `use_range` is feet |
| `equip.slot` | hand / body / head / finger / …, [Is Equippable?] + [Is Wearable?] | one field replaces both flags (§11) |
| `equip.defense` | defence contribution, [Armor Class] | written in `system` notation (§6) |
| `container.slots` | [Number Of Inventory Slots] | ambiguous: capacity of the container, or slots the item occupies |
| `charges.max` | [Use(s)] | `uses_current` is instance state, not part of the definition |
| `aspects.plot` | [Is Plot Item?] | cannot be sold or dropped; no runtime support |
| `aspects.scripts` | [Script(s) To Attach] | undefined; nothing in the repo uses the phrase |

## 5. Definition, instance, projection

Three layers; the wizard authors only the first.

**Definition** — this document. Shared, genre-parameterised, no mutable state.

**Instance** — per character or per placement: `{ id, quantity, charges_current, equipped,
container_contents, location }`. No structure for this exists today: `uses_current` lives on
a capability inside `playerCharacterTemplate`, and imported items are flattened into
capabilities with their score baked into the sheet.

**Projection** — the `Char_Capability` the game checks, derived from definition + character +
instance. The item supplies damage, range, defence and charges; the character supplies
`score`, from `skill_gate.skill`. The conversion document's pistol (score 54, damage 25,
13 uses) is a projection: 54 is the detective's skill, not the gun's.

**Consequence of composition:** an item with both `weapon` and `equip` cannot project onto a
single capability. `set_defense()` sums `score + modifier` over capabilities with `defend`,
and `get_percent()` returns `score + modifier` for attack rolls — one number cannot be both a
bash accuracy and a defence contribution. Such an item projects to two capabilities, so the
derived-capability naming needs a suffix convention (`small_shield`, `small_shield_defense`).

## 6. Notation: one system per item

The item declares `system` once. Its numeric fields are written in that system's notation,
converted to backend values when the item is saved, and the raw notation is kept alongside —
the same arrangement a capability already uses, where `score` holds the backend number and
`Game_Raw` holds what the source system said.

```json
{
  "system": "OPEND6",
  "aspects": {
    "weapon": {
      "damage": { "raw": "STR+1D", "backend": null }
    }
  }
}
```

`backend` stays null until #122 decides the scale.

Two properties of the existing conversion pipeline force keeping both:

- **It is lossy.** `Dice = 1 + floor(Percentile/25)`, `Bonus = floor(remainder/10)`. `3D+2` →
  70 → `3D+2` round-trips, but 74 and 99 both collapse. Storing only the backend value
  silently changes what the author typed.
- **It is one-way.** `Convert_OPEND6_FANTASY.gd` `FUNC_1()` converts notation → percentile;
  the reverse exists only as a comment and `GSP_Lookups._build_output_char()` is a stub. If
  only the backend value is stored, nothing can reproduce the notation.

Fields written in the system's notation:

| field | example |
| --- | --- |
| `weapon.damage` | `3D+1` (D6) |
| `equip.defense` | `+1D+2` (D6) |
| `effect.amount` | `+1D` vs a flat number |
| `skill_gate.required_level` | dice, or 1–20, or 0–100 |
| `economy.weight`, `economy.cost`, `resale_value` | units and currency |
| `weapon.range.max_range` | metres vs feet |

Counts and structure are not: `charges.max`, `container.slots`, `plot`, `names`,
`descriptions`, and the presence of aspects are system-neutral.

Units follow from the system — D6 is SI, the D&D family is imperial — so a small
`system → units` table replaces a unit field on every weight and range.

**Display resolution** is therefore: the item's own notation for the item's own system; the
converted backend value for play. If the running system differs from the item's and no
converter exists for that field, show the backend value; do not silently show a foreign
notation.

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

## 7. Default name and description, overridden per genre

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

## 8. Worked example

A companion file for `Module_Demo_003_Loc`. The module XML is unchanged; this file holds the
definitions and where they start. The `_notes` entries are author comments stored as data,
because the JSON parser rejects comment syntax and a wizard round-trip would strip it.

```json
{
  "_notes": [
    "Companion item file for Module_Demo_003_Loc. The module XML is unchanged.",
    "Exercise values are illustrative, not D6 rules text.",
    "backend is null pending #122: no damage or defence scale exists yet.",
    "Keys beginning with _ are author notes and are ignored by the loader."
  ],
  "module": "demo_003_loc",
  "definitions": [
    {
      "id": "small_shield",
      "system": "OPEND6",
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
      "used_description": null,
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
      "system": "OPEND6",
      "name": { "default": "Quiver" },
      "description": { "default": "A leather tube with a strap." },
      "aspects": { "container": { "slots": 20 } }
    },
    {
      "id": "arrow",
      "system": "OPEND6",
      "name": { "default": "Arrow" },
      "stackable": true,
      "aspects": {
        "weapon": {
          "damage": { "raw": "1D", "backend": null },
          "range": { "type": "ranged", "max_range": 100 }
        }
      }
    }
  ],
  "provisions": [
    {
      "space": "River_001",
      "items": [
        {
          "id": "quiver",
          "quantity": 1,
          "contents": [ { "id": "arrow", "quantity": 10 } ]
        }
      ]
    }
  ]
}
```

What the example is showing:

- `name` and `description` share the same `{default, overrides[]}` shape, so a genre can
  replace either independently. Per-field inheritance is the trade-off noted in §7.
- One `system` per definition, and units follow from it: the arrow's `max_range` is 100
  metres because the system is D6, not feet.
- `stackable` sits on the definition, because it governs what instances may do — split,
  merge, count — rather than being an aspect.
- `provisions` nests (a quiver containing arrows), which is the concrete reason this is a
  JSON companion rather than an XML element under `Space`.
- `backend` is null rather than guessed. If the *ability* formula were reused, a `3D+1`
  sword would become 60 — 60 damage against a 0–100 Health pool, which is the argument for a
  separate damage scale (#122). Note also that D6 weapon damage is often `STR+1D`:
  attribute plus dice, which `FUNC_1()` cannot parse because it slices on `D` and `+`.
- `module` is a proposed key pending #129, since module files cannot declare an id yet.

**Known gap.** `used_description` and `effect` are item-level here, but both are arguably
per *use action*: a potion drunk heals, thrown breaks; a wand may have two spells. The
wireframe's single *Used Desc* assumes a one-use consumable. If that survives review, both
fields move into a `uses[]` list of `{ id, description, effect, consumes }` entries, and this
example becomes a list of one. See §11 question 15.

## 9. Where an item lives, and how it reaches a module

Not decided; this is the blocking question on #120.

1. **New `<Item>` nodes in module XML.** The module format is flat
   (`Region → Location → Space → Id/Start/Action/A_Params/Text/Option_Labels_n/Option_GoTos_n`)
   and `Game.gd`'s `loadGameNode()` ignores unknown tags, so both the parser and the module
   wizard's node lists (`module_creation_wizard.gd:49-50`) would need extending. The nesting
   in §3 fits this format poorly.
2. **A separate item library file** (JSON, alongside `GAL_test.json` / `GSP_test.json`), with
   modules referring to items by `id`. Fits how the game already loads libraries, and keeps
   definitions out of the module.
3. **A database.** The `godot-sqlite` addon is present, and the genre-substitution prototype
   already has an `Item` table; PostgreSQL sandboxes exist under `Phase2/Archive/Databases`.

## 10. Schema shape

The genre-substitution prototype is item-centric and already carries the tuple list:
`Item(primaryKey, baseName)` + `Collection(primaryKey, itemID, genreName, itemAlias)`.

`GenreDatabaseSchemas.md` in this folder cannot express per-genre names as written:
`items(item_id, name)` holds one name, `synonyms(item_id, synonym)` has no genre column, and
`items_genres(item_id, genre_id)` links item to genre without a name. Normalising:

```sql
items(id, system, ...)                          -- id, the item's system, and the aspects
item_names(item_id, genre, name, description)   -- default row has genre NULL
```

`synonyms` becomes `item_names`; `items_genres` collapses, because a name row already carries
its genre — "an item belongs to several genres" means "it has a name in several genres". No
notation table is needed under §6: the raw notation and the backend value live on the item,
in its one system. If per-system variants are ever wanted, they become
`item_variants(id, system, ...)`, not per-field lists.

## 11. Open questions

| # | question | issue |
| --- | --- | --- |
| 1 | Where does a created item live, and how does a module refer to it? | #120 |
| 2 | What is the canonical damage (and defence) value, per system? | #122 |
| 3 | Does `equip.slot` replace both `Is Equippable?` and `Is Wearable?`, or is there a real distinction? | #120 |
| 4 | Is `skill_gate.required_level` a hard gate or a penalty below threshold? | #120 |
| 5 | `container.slots` — capacity of the container, or slots the item occupies? | #120 |
| 6 | What is a "script" in `Script(s) To Attach`? Nothing in the repo uses the term. | #120 |
| 7 | Does `effect` fire on use, or while equipped? The latter needs an equipped-effects pass that does not exist. | #120 |
| 8 | Currency and units for `economy`; can cost be converted between systems at all? | #120 |
| 9 | What does a non-percentile character lose? `Health` exists only for `BCIRPG_PERCENTILE`. | #122 |
| 10 | Is a coin an item here, or is currency its own concept (stackable, denomination)? | #120 |
| 11 | Rename `OPEND6_FANTASY` → `OPEND6` before anything keys off the system id. | #121 |
| 12 | Is one item per `id` enough (converted when the running system differs), or are hand-authored per-system variants needed? Currently one is enough, because nothing converts items at play. | #120 |
| 13 | `GAMES` has no editor in the toolset and can list systems with no converter. Should the wizard validate the system, or is the toolset out of scope for systems? | #120 |
| 14 | Does the MVP need an inventory at all, or do items stay as character-sheet capabilities? Nothing in play can hold or use one today (§12). | #120 |
| 15 | Are `used_description` and `effect` per use action rather than per item — a potion drunk vs thrown, a wand with two spells? The wireframe's single *Used Desc* assumes one use (§8). | #120, #128 |

## 12. There is no runtime inventory

The wizard produces item *definitions*. Nothing in the MVP game can hold, show or use one.
Saying so plainly matters, because it changes what "done" means for #120.

From the current MVP (`Phase2/MVP/Game/bcirpg_game_mvp_2024_0831A`):

- **No inventory anywhere.** `inventory`, `backpack`, `equipment`, `carrying`, `pickup` and
  `drop` appear in no runtime script or scene. `playerCharacterTemplate` holds
  `player_capabilities`, `name`, `profession`, `quote` and `pcText` — no item list. The
  character-creation UML's `equipment [] : Item` never became code.
- **The only item-shaped data is capabilities.** Importing a character CSV turns every
  unrecognised column into a capability, which is why the sample sheets end with
  `The One Ring`, `Sting`, `Healer's Kit`, `Weapon`, `Armor`. The sheet is displayed as text
  (`Game.gd:89`), so a player sees `Sting: 50` and nothing more. `Capacity.tscn` is the form
  that creates such a capability by hand.
- **No way to touch an item.** `CommandProcessor.gd` handles exactly `Go`, `Wait`, `Talk`,
  `Examine`, `Scream`; `Examine` is a stub returning "[Dictionary lookup forthcoming]". No
  take, drop, use, equip or inventory verb exists.
- **No module action grants one.** `A_Params` never names an item — in the demo modules its
  values are a target name, an ability code, a location id or a modifier.
- **Item capabilities are inert.** Nothing outside the character-creation forms reads
  `attack`, `impact_amount`, `use_range` or `uses_*`. Conflicts pick from fixed stat groups
  (`ConflictManagerD20.gd:23-28`), so a weapon capability is never consulted, and damage
  comes from `1 + abs(margin)/5` (`SimpleConflict.gd:90`) regardless of what is carried.
  See §13.

Structures that look like an inventory but are not: `Phase2/Archive/Databases/
TempFolderForDatabases/player.db` (`Actor(..., items INTEGER, gold INTEGER)` — a count, in an
archived sandbox) and `_toArchive/ImportCharacter_Legacy.gd`, which once had
`pSingleton.weapon` and `pSingleton.armor` fields.

**Consequence.** Whatever the storage decision in §9, the MVP needs one of two new things
before an item can appear in play:

1. an **inventory record** on the character — `{id, quantity, charges_current, equipped}` —
   state the model has never held; or
2. **materialisation as capabilities** at grant time, which reuses the existing model but
   still needs a grant path that does not exist.

Either way, a module needs an action to grant or remove an item, and the module format has no
concept of one. That, rather than definition storage, is the larger half of #120.

## 13. What the runtime reads today

Only `name`, `score`, `modifier` and `defend` are consumed by gameplay:

- `PcConflictStats.get_percent()` → `score + modifier`
- `set_defense()` → sums `score + modifier` over `defend` capabilities
- `set_health()` → derives Health from `CO`

Nothing reads `attack`, `uses_*`, `impact_*`, `use_range`, `duration`, `recharge` or `reload`
— the character forms write them and nothing consumes them. Conflict damage is invented on
the spot (`SimpleConflict.gd:90`, `CombatManager.gd:129`), and the rules are fixed to
`ConflictManagerD20` regardless of the chosen system.

The chosen **system** touches play in exactly one place, a display choice
(`Game.gd:85`: the percentile sheet for `BCIRPG_PERCENTILE`, otherwise the output sheet),
plus one indirect effect: conflicts need a percentile character, because `Health` exists only
on one (`PcConflictStats.gd:8`), so any other system makes conflicts fail with "missing
capabilities this conflict needs: Health". The setting does not even survive a restart
(#99), so a session runs as `OPEND6_FANTASY` unless it is set again.

The chosen **genre** is live every turn: `Game.gd:372` runs
`GAL.genrify(settings.genre_selection, ...)` over every `**/word**` flag in module text.

So most of this schema defines a contract the game has not started honouring. Every field
added here is a commitment, and the ones with no consumer — the whole `weapon` block, the
whole `equip` block, `effect`, `charges`, `container`, `scripts` — are the ones worth arguing
about before they are written down as final.
