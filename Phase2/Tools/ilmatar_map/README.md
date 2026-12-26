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

North is up. Each place stands on the square its own name claims, drawn the way
his own names read them: the letters running west to east along the top and the
numbers counting south down the side, so that `d9SebastianWest` lies west of the
woods `e9`, `e10SebastianSouth` south of it, and `g5BoatNorth` north of the ship
`g9` — all three of the names he wrote a direction into come out true, and under
the other reading none of them does. That is the reading the game's options use
too: an option's direction is read from the two places' own squares, so a step
says north when the room it leads to stands north here, whatever wall of its own
room the author put the door or trigger in. His way out answers only where the
map cannot — a room off it, which is the castle grounds, the Great Hall and the
tool's own room — and one step, the castle grounds' door sixteen metres into its
room, states no direction at all.

His rooms are built the other way round — a quarter turn from this, which is the
thing the note on the page measures — and where the two disagree, the drawing
follows his words.

The page measures the disagreement rather than asserting it, three ways, all
against where the author himself put things:

- **The edge each way out stands on.** `build.py` scores all eight ways of
  reading his two axes against it; the reading his rooms are laid out by fits 29
  of the 39 ways out that stand on an edge and join a second room with a square,
  against 20 for the next-best reading and **5 for the one his names describe**.
- **The spot each step puts a player down on** (the object the way out names in
  its `LinkedTo`). Of the 36 steps whose landing spot also has an edge, his
  rooms' reading fits 30 and his names' reading 2.
- **The steps the module agrees with itself about** — the way out's edge and the
  landing spot naming opposite sides of the two rooms. There are 27 of them, and
  his rooms' reading fits 25 where **his names' reading fits none**. That is the
  count that settles where his rooms are: wherever the module is not
  contradicting itself, the reading his names describe is the wrong one. The
  drawing follows those names anyway — what is being told to a player is which
  way the next place lies, and that is what the author wrote down.

The page's first note says all of this, and the walk from the beach to every
place in the game's own words is the places table's last column.

The run names every way out that either reading has trouble with, under the keys
`Documentation/ScriptsAndState.md` §2 quotes — the page's own counts are its
counts, so the two can be read against each other. One difference to read them
by: the page counts the source's own ways out, one per door or trigger, **47**,
where the converter counts one option for each pair of rooms, **43**, because
three triggers run between the hay field and the kelp shore in each direction.
So a key can print a different number in either run, and each is its own.

- `exits_with_a_way_out_on_an_edge` — **39** of the run's 43 ways out stand
  against an edge of the room they leave (the page, counting one per door or
  trigger, says 43 of its 47); the four that do not are the castle grounds' door
  into the Great Hall and three paths left out in the open, the ship's, the kelp
  shore's and Stephano's camp's.
- `exits_without_a_direction` — the one step with nothing to say: the castle
  grounds' door into the Great Hall stands near no edge of its room and joins no
  square, so its option reads "Go to the Great Hall" and no further. The other
  three of the four off-edge steps do get a direction — the map answers for them
  where the wall cannot.
- `MAP_SQUARE` — the eight readings scored against the edges, and how many ways
  out each one fits.
- `exits_the_edge_calls_otherwise` — **33** of the run's 43 (the page says 34 of
  its 47): the ways out whose own wall and the author's map put the step in
  different directions. The map is what the option says, because where a place
  lies is the thing a player is being told, and a doorway in a room's south wall
  says nothing about where the place behind it is.
- `ways_that_do_not_line_up` — **10** of the run's 43 (the page says 11 of its
  47): the ways out whose own two ends disagree about the direction — a way out
  on one room's north edge that sets a player down on the next room's north
  edge, when it should be the south one. His placement, not this drawing's
  reading, and neither end is corrected for the other.

The four steps the author's own way out answers, the map having nothing to say
about either room — between the beach and the castle grounds, and the Great
Hall's two doors — the run names under its count of the ways out that stand on an
edge.

`Documentation/ScriptsAndState.md` §2 is the same measurement written out.
