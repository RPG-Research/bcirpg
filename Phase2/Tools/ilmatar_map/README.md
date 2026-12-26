# The Ilmatar island map

One page: every place in the Phase 1 module on the author's own map squares,
each with the recreation's name for it and the module's resref, and every way
from one place to the next.

```bash
python3 Phase2/Tools/ilmatar_map/build.py
```

writes `index.html` and `map.svg` beside this file. Nothing on the page is typed
by hand: the places and the ways out come out of the source `.mod`, the ways on
come out of the recreation's module document, and whether a door draws anything
comes out of the install's own `doortypes.2da` / `genericdoors.2da`. So re-run it
whenever the converter or the module changes.

It needs, all of them already in the tree:

- `Phase1/P1_Ilmatar_Masterv5c_DKM_updates.mod` — the source.
- `Phase2/MVP/Game/bcirpg_game_mvp_2024_0831A/modules/Module_Demo_004_Tempestia.json`
  — the conversion it draws.
- `Phase2/Tools/nwn_area_text.json` — the hand-written titles.
- The Neverwinter Nights install under `~/.steam` — for the 2da tables and the
  tile walkmeshes.
- `Phase2/Tools/nwn_to_module.py` and `nwn_base_data.py`, imported, not copied.

North is up. Each place stands on the square its own name claims, drawn with the
numbers running west to east along the top and the letters north to south down
the side. The arrows, though, follow where the author actually put the ways out,
and his compass words do not run the way his areas lie — the woods he called
southern stands east of one place and south of another — so an option can read
"Go east to the southern woods". The page's first note says so, the run names
every exit where the name and the way out disagree, and
`Documentation/ScriptsAndState.md` §2 has the measurement behind it.
