# The Ilmatar island map

One page: every place in the Phase 1 module on the author's own map squares,
each named three ways — what the recreation calls it, the `Name` the author
typed on the area in the original, and the module's resref — and every way from
one place to the next.

```bash
python3 Phase2/Tools/ilmatar_map/build.py
```

writes `index.html` and `map.svg` beside this file. Nothing on the page is typed
by hand: the places, their two source names and the ways out come out of the
source `.mod`, the ways on come out of the recreation's module document, and
whether a door draws anything comes out of the install's own `doortypes.2da` /
`genericdoors.2da`. So re-run it whenever the converter or the module changes.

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
"Go east to the southern woods".

The page measures that rather than asserting it, three ways, all against where
the author himself put things:

- **The edge each way out stands on.** `build.py` scores all eight ways of
  reading his two axes against it; the drawing's reading fits 29 of the 39 ways
  out that stand on an edge and join a second room with a square, against 20 for
  the next-best reading and 5 for the one his names describe.
- **The spot each step puts a player down on** (the object the way out names in
  its `LinkedTo`). Of the 36 steps whose landing spot also has an edge, the
  drawing's reading fits 30 and his names' reading 2.
- **The steps the module agrees with itself about** — the way out's edge and the
  landing spot naming opposite sides of the two rooms. There are 27 of them, and
  the drawing's reading fits 25 where his names' reading fits none. That is the
  count that settles it: wherever the module is not contradicting itself, the
  names read the ordinary way are simply wrong, and the drawing is right.

The page's first note says all of this, and the walk from the beach to every
place in the game's own words is the places table's last column.

The run names every way out that either reading has trouble with, under the keys
`Documentation/ScriptsAndState.md` §2 quotes — the page's own counts are its
counts, so the two can be read against each other:

- `exits_with_a_way_out_on_an_edge`, and `exits_without_a_direction` for the few
  ways out standing nowhere near an edge of the room they leave, which state no
  direction at all and are left out of the counts below.
- `MAP_SQUARE` — the eight readings scored against the edges, and how many ways
  out each one fits.
- `exits_the_names_call_otherwise` — the ways out the author's square names call
  the other way round. The direction is taken from the way out, which is what a
  player walks, not from the squares it stands between.
- `ways_that_do_not_line_up` — the ways out whose own two ends disagree about the
  direction: a way out on one room's north edge that sets a player down on the
  next room's north edge, when it should be the south one. His placement, not
  this drawing's reading, and neither end is corrected for the other.

`Documentation/ScriptsAndState.md` §2 is the same measurement written out.
