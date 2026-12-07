# Item Creation Wizard

Design material for the toolset's item creation wizard (the "Items Creation Wizard" /
"Item Wizard" screen).

## Files

| File | What it is |
| --- | --- |
| `dwm_2021-05-23_13-05-06.png` | Screenshot of the original wireframe, dated 2021-05-23. This is the surviving copy of the design. |
| `item_creation_wizard_2021_0523_reconstruction.drawio` | Editable redraw of that screenshot. Layout and labels match the PNG; positions, greys and fonts are approximate. |

## Why the screenshot is the source

The original `.drawio` source was corrupted. It lived in
`Flowcharts/modgodToolset/ItemCreation/` and was deleted during the 2021 folder
reorganization (commit `5d14b53`), leaving only the PNG. The `.drawio` here is a
reconstruction, not the original file: it is not pixel-perfect and it carries no
history from the lost version.

## Screen contents, as drawn

Left column:

- Genre (Selection), Skill Used — dropdowns
- Item Name For Genre
- Item Tag In Toolset/Code
- Base Desc
- Used Desc (Optional, only if use count > 0)
- Cost, Weight, Resale Value
- (Bonus/Penalty)
- Number Of Inventory Slots, Is Container?

Right column:

- Required Skill Level
- Script(s) To Attach — dropdown
- Is Weapon? → Damage Dice (`[ ] D [ ]`) and Damage Modifier
- Is Equippable? → Armor Class
- Is Wearable?
- Is Ranged? → Max Range
- Is Plot Item?
- Is Consumable? → Use(s)

Bottom: Confirm Edits, Create Item.

## Still undefined

The wireframe does not say where a created item is stored or how it reaches a game
module. At present the module format
(`Region → Location → Space → Id/Start/Action/A_Params/Text/Option_Labels_n/Option_GoTos_n`)
has no item node, and items exist only on characters, as `Char_Capability` objects in
`Phase2/MVP/Game/bcirpg_game_mvp_2024_0831A/globalScripts/Char_Capability.gd`.
That storage decision has to be made before the wizard can save anything.

## See also

`Phase2/Godot_Toolset/Documentation/ItemSchemas.md` — a design note proposing the item
definition model these wireframe fields imply, with the open questions listed.