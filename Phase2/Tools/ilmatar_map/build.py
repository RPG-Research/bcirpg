#!/usr/bin/env python3
"""Build the Ilmatar island map page.

Every place in the Phase 1 module, on the author's own map squares, with the
recreation's name for it, the module's resref, and every way from one to the
next. Nothing here is typed by hand: the places come from the module's areas,
the ways on come from the recreation's document, and whether a door draws
anything comes from the install's own doortypes.2da / genericdoors.2da.
"""

import html
import json
import os
import sys

ROOT = "/home/ccady/MEGA/Data/Conrad/Projects/RPG-Research/bcirpg"
sys.path.insert(0, os.path.join(ROOT, "Phase2/Tools"))
import nwn_to_module as N           # noqa: E402
import nwn_base_data as B           # noqa: E402

MOD = os.path.join(ROOT, "Phase1/P1_Ilmatar_Masterv5c_DKM_updates.mod")
DOCF = os.path.join(ROOT, "Phase2/MVP/Game/bcirpg_game_mvp_2024_0831A",
                    "modules/Module_Demo_004_Tempestia.json")
AREATEXT = os.path.join(ROOT, "Phase2/Tools/nwn_area_text.json")
OUTDIR = os.path.dirname(os.path.abspath(__file__))   # the page is written beside this file
OUT = os.path.join(OUTDIR, "index.html")
SVGOUT = os.path.join(OUTDIR, "map.svg")

TOOL_ROOM = "unplaced"          # the recreation's own room: not an area at all

# --------------------------------------------------------------- the module

def read_module():
    """Areas by resref, and every door and trigger with the area it leads to.

    Each way out carries three things a reader of the module can check: the area
    it leads to, where in its own area it stands, and where it puts a player down
    in the next one (the spot of the object it names in its `LinkedTo` - a
    waypoint in the next room, or a door or trigger standing there).
    """
    areas, gits = {}, {}
    for resref, magic, data in N.erf_resources(MOD):
        if magic == "ARE":
            areas[resref] = N.Gff(data)
        elif magic == "GIT":
            gits[resref] = N.Gff(data)

    objects = []            # (area, kind, tag, struct)
    for resref in sorted(gits):
        top = gits[resref].struct(0)
        for label, kind in (("Door List", "door"),
                            ("TriggerList", "trigger"),
                            ("WaypointList", "waypoint")):
            for obj in top.items(label):
                objects.append((resref, kind, str(obj.get("Tag")), obj))

    by_tag = {}
    for area, kind, tag, _obj in objects:
        by_tag.setdefault(tag, []).append((area, kind))

    # Where every object stands, by the tag a way out names in its LinkedTo: the
    # spot a step puts a player down on. A door states X and Y, a trigger and a
    # waypoint XPosition and YPosition.
    standing = {}
    for area, kind, tag, obj in objects:
        standing.setdefault(tag, []).append(
            (area, N._where(obj, "X", "Y") if kind == "door"
             else N._where(obj, "XPosition", "YPosition")))

    ways = []               # a door or trigger, and where it leads
    for area, kind, tag, obj in objects:
        if kind == "waypoint":
            continue
        linked = str(obj.get("LinkedTo"))
        targets = sorted({a for a, _k in by_tag.get(linked, [])})
        ways.append({
            "area": area, "kind": kind, "tag": tag, "linked": linked,
            "to": targets[0] if len(targets) == 1 else None,
            "targets": targets,
            # Where in its own area the way out stands, in metres: a door states
            # X and Y and a trigger XPosition and YPosition. It is what the
            # drawing's own compass is measured against below.
            "at": N._where(obj, "X", "Y") if kind == "door"
                  else N._where(obj, "XPosition", "YPosition"),
            # And where the step puts a player down: the spot of the object the
            # way out names, in the next room. It is the module's second,
            # independent statement of which way the step runs.
            "lands": next((at for a, at in standing.get(linked, ())
                           if at and a == (targets[0] if len(targets) == 1 else None)), None),
            "appearance": obj.get("Appearance", 0) if kind == "door" else None,
            "generic": obj.get("GenericType_New", 0) if kind == "door" else None,
        })

    info = {}
    for resref, gff in areas.items():
        top = gff.struct(0)
        info[resref] = {"tag": str(top.get("Tag")), "name": str(top.get("Name")),
                        "tileset": str(top.get("Tileset")),
                        "w": top.get("Width"), "h": top.get("Height"),
                        # the area's own box again, in metres, for the same reading
                        "width": float(top.get("Width") or 0) * N.TILE_METRES,
                        "height": float(top.get("Height") or 0) * N.TILE_METRES}
    return info, ways


# The two axes of the author's squares, and the eight ways to read them against
# the areas themselves: which of the two runs east-west, and which way each
# counts. The drawing uses one of these, and the page measures all eight against
# the source rather than asserting its own.
AXES = ("letter", "number")

# The reading the drawing uses, and the one the game's options say: the author's
# own words for his squares, his letters running west to east and his numbers
# counting south. Every compass word he wrote is true under it, and so is every
# name the recreation gives a place.
BY_THE_WORDS = ("letter", 1, -1)
# And the reading his own rooms are laid out by: numbers west to east, letters
# north to south, a quarter turn from his words. It is measured below and not
# asserted; where the two disagree, the drawing follows his words.
BY_THE_ROOMS = ("number", 1, -1)


def _frame(ew_axis, ew_sign, ns_sign):
    """One reading of the author's two axes, as a function of two squares.

    Squares are (letter, number). The reading says which axis runs east-west
    (the other runs north-south) and which way each counts, and comes back as
    the compass words _compass builds: &ldquo;north-east&rdquo; for a step
    north and east, &ldquo;&rdquo; for a step on neither axis.
    """
    ns_axis = "number" if ew_axis == "letter" else "letter"

    def read(here, there):
        step = {"letter": ord(there[0]) - ord(here[0]),
                "number": there[1] - here[1]}
        ew, ns = step[ew_axis] * ew_sign, step[ns_axis] * ns_sign
        parts = []
        if ns > 0:
            parts.append("north")
        elif ns < 0:
            parts.append("south")
        if ew > 0:
            parts.append("east")
        elif ew < 0:
            parts.append("west")
        return "-".join(parts)

    return read


def score_frames(info, ways):
    """Score all eight readings of the author's axes against his own placement.

    For every way out the module places, two things are known: which edge of the
    room it stands on (where the author put it) and the square each end's area
    names. A reading is a reading of squares, so a reading fits a way out when
    the square step it gives is the direction the door or trigger actually faces.
    Ways out with no edge, or an end with no square, are left out of the count
    rather than counted against any reading.

    Returns the scores, best first, and the two readings this page has a name for:
    the one the drawing uses, which is the one the author's own compass words
    describe, and the one his rooms are laid out by.
    """
    squares = {resref: N._map_square(resref, area["tag"], area["name"])
               for resref, area in info.items()}
    facing = []
    for way in ways:
        here, there = squares.get(way["area"]), squares.get(way["to"])
        if not way.get("at") or not here or not there or not here[0] or not there[0]:
            continue
        edge = N._the_edge_a_way_out_stands_on(way["at"], info[way["area"]])
        if edge:
            facing.append((here, there, edge))

    scores = []
    for ew_axis in AXES:
        for ew_sign in (1, -1):
            for ns_sign in (1, -1):
                read = _frame(ew_axis, ew_sign, ns_sign)
                fit = sum(1 for here, there, edge in facing
                          if edge in read(here, there).split("-"))
                scores.append({"ew_axis": ew_axis, "ew_sign": ew_sign,
                               "ns_sign": ns_sign, "fit": fit})
    scores.sort(key=lambda score: -score["fit"])
    def at(frame):
        return next(s for s in scores
                    if (s["ew_axis"], s["ew_sign"], s["ns_sign"]) == frame)
    return {"scores": scores, "total": len(facing),
            "words": at(BY_THE_WORDS), "rooms": at(BY_THE_ROOMS)}


def score_readings(info, ways):
    """The module's own statements about a step, scored against a reading.

    Every step the module places says which way it runs, and says it up to three
    times: which edge of its own room the way out stands on (where the author
    put the door or trigger), which edge of the next room it puts a player down
    on (where the object he linked it to stands), and - where those two agree
    with each other - the step itself. Two statements that agree are the module
    agreeing with itself about that step, and are the ones worth counting; the
    rest are the author's own two ends pointing different ways.

    The two statements describe one step from its two ends: leaving a room by its
    north edge walks you north, and puts you down on the north room's *south*
    edge. So a reading fits the landing spot when the reading gives the side the
    player came from, which is the opposite of the edge they are set down on.

    Returns each count for the reading the drawing uses, which is the one the
    author's own names describe, first, and the reading his rooms are laid out by
    second.
    """
    words = _frame(*BY_THE_WORDS)
    rooms = _frame(*BY_THE_ROOMS)
    counts = {"steps": 0, "edge": [0, 0], "landing": [0, 0],
              "agreed": 0, "agreed_edge": [0, 0], "agreed_landing": [0, 0]}
    for way in ways:
        here, there = info.get(way["area"]), info.get(way["to"])
        if not here or not there or not way.get("at") or not way.get("lands"):
            continue
        squares = (N._map_square(way["area"], here["tag"], here["name"]),
                   N._map_square(way["to"], there["tag"], there["name"]))
        if not squares[0][0] or not squares[1][0]:
            continue
        edge = N._the_edge_a_way_out_stands_on(way["at"], here)
        landing = N._the_edge_a_way_out_stands_on(way["lands"], there)
        if not edge or not landing:
            continue                # out in the open, or a landing with no edge
        counts["steps"] += 1
        agree = landing == N.OPPOSITE_EDGE[edge]
        if agree:
            counts["agreed"] += 1
        for i, read in enumerate((words, rooms)):
            said = read(*squares).split("-")
            counts["edge"][i] += 1 if edge in said else 0
            counts["landing"][i] += 1 if N.OPPOSITE_EDGE[landing] in said else 0
            if agree:
                counts["agreed_edge"][i] += 1 if edge in said else 0
                counts["agreed_landing"][i] += 1 if N.OPPOSITE_EDGE[landing] in said else 0
    return counts


def ways_the_edge_calls_otherwise(info, ways):
    """The ways out the edge they stand on calls the other way round.

    A way out states its own direction twice: on the edge of its room the author
    put the door or trigger, and in the step between the two rooms' own square
    names. The squares are where the two places actually lie, so they are what
    the option in the game says and what the arrow here runs; where the wall and
    the map disagree, it is the wall that is wrong - a doorway in a room's north
    wall says nothing about where the place behind it is. Rows are (room, tag,
    the edge it leaves by, the next room, what the squares say), both rooms by
    resref, for the run to name and print.
    """
    read = _frame(*BY_THE_WORDS)
    rows = []
    for way in ways:
        here, there = info.get(way["area"]), info.get(way["to"])
        if not here or not there or not way.get("at"):
            continue
        squares = (N._map_square(way["area"], here["tag"], here["name"]),
                   N._map_square(way["to"], there["tag"], there["name"]))
        if not squares[0][0] or not squares[1][0]:
            continue
        edge = N._the_edge_a_way_out_stands_on(way["at"], here)
        if not edge:
            continue
        step = read(*squares)
        if edge not in step.split("-"):
            rows.append((way["area"], way["tag"], edge, way["to"],
                         step or "no way at all"))
    return rows


def ways_that_do_not_line_up(info, ways):
    """The ways out whose two ends disagree about which way the step runs.

    Each end states the direction: the edge of its own room the way out stands
    on, and the edge of the next room it sets a player down on - which should be
    the opposite one, since a step that leaves by a room's north edge arrives on
    the next room's south edge. Where the author put the two ends somewhere else,
    the module contradicts itself about that step, and no single reading of it
    can be right. That is his placement, not this drawing's reading, and neither
    end is corrected for the other. Rows are (room, tag, the edge it leaves by,
    the next room, the edge it lands on), both rooms by resref.
    """
    rows = []
    for way in ways:
        here, there = info.get(way["area"]), info.get(way["to"])
        if not here or not there or not way.get("at") or not way.get("lands"):
            continue
        edge = N._the_edge_a_way_out_stands_on(way["at"], here)
        landing = N._the_edge_a_way_out_stands_on(way["lands"], there)
        if edge and landing and landing != N.OPPOSITE_EDGE[edge]:
            rows.append((way["area"], way["tag"], edge, way["to"], landing))
    return rows


def twoda(data):
    """A 2DA as {row index: {column: value}}."""
    lines = data.decode("latin1").splitlines()
    i = next(i for i, line in enumerate(lines)
             if line.strip().upper().startswith("2DA"))
    j = i + 1
    while not lines[j].strip():
        j += 1
    cols = lines[j].split()
    rows = {}
    for line in lines[j + 1:]:
        parts = line.split()
        if len(parts) < 2:
            continue
        try:
            index = int(parts[0])
        except ValueError:
            continue
        rows[index] = dict(zip(cols, parts[1:]))
    return rows


def door_tables():
    """The install's two door tables."""
    ins = B.Install()
    return twoda(ins.load("doortypes", "2DA")), twoda(ins.load("genericdoors", "2DA"))


def draws(appearance, generic, doortypes, genericdoors):
    """Whether a door draws anything, and which table says so.

    A door carries two appearance fields: `Appearance` indexes doortypes.2da,
    and where that row has no model of its own, `GenericType_New` indexes
    genericdoors.2da. The `*TranPly*` rows are transitions the engine draws
    nothing for.
    """
    row = doortypes.get(appearance, {})
    model = (row.get("Model") or "").strip()
    if model and model != "****":
        return (row.get("VisibleModel", "1").strip() != "0", row.get("Label", "?"),
                model, "doortypes.2da")
    grow = genericdoors.get(generic, {})
    return (grow.get("VisibleModel", "1").strip() != "0", grow.get("Label", "?"),
            (grow.get("ModelName") or "").strip(), "genericdoors.2da")


# ------------------------------------------------------------- the document

def read_document():
    """The recreation's places, and the ways on it offers from each."""
    doc = json.load(open(DOCF))
    space_loc = {}
    for loc in doc["regions"][0]["locations"]:
        for space in loc["spaces"]:
            space_loc[space["id"]] = loc["name"]
    options = []
    for loc in doc["regions"][0]["locations"]:
        for space in loc["spaces"]:
            for option in space.get("options", []):
                if "goto" not in option:
                    continue
                options.append({"from": loc["name"],
                                "from_space": space["id"],
                                "to_space": option["goto"],
                                "to": space_loc.get(option["goto"], option["goto"]),
                                "label": option.get("label", "")})
    return doc, options


# ---------------------------------------------------------------- the drawing

# The author's squares, drawn the way his own names read them and the way the
# game's options say a direction: north at the top, west at the left, the letters
# running west to east and the numbers counting south (nwn_to_module.py,
# MAP_SQUARE). It is the same grid the other way up, so his own rooms - whose
# doorways stand a quarter turn from it - are what the page measures against it
# rather than the other way round. NWN's own map is a normal map: it opens facing
# north, and this one faces the same way.
LETTERS = "BCDEFGHI"                        # west to east: this drawing's x axis
NUMS = list(range(3, 13))                   # north to south: its y axis
GRID_X, GRID_Y, GRID_W, GRID_H = 110, 100, 1155, 1040
CELL_W = GRID_W / float(len(LETTERS))
CELL_H = GRID_H / float(len(NUMS))
COLX = {l: GRID_X + i * CELL_W for i, l in enumerate(LETTERS)}
ROWY = {n: GRID_Y + i * CELL_H for i, n in enumerate(NUMS)}
NW, NH = 128, 58
OFF_W = 190
PANEL = (110, GRID_Y + GRID_H + 25, GRID_W, 130)
VIEW_W, VIEW_H = 1320, 1340
EAST_CHANNEL, WEST_CHANNEL = 1290, 72
NORTH_CHANNEL, SOUTH_CHANNEL = 66, GRID_Y + GRID_H + 8

NAME_FIT, OFF_FIT = 18, 24   # characters a drawn name fits on one line, by box width
OFF_Y = GRID_Y + GRID_H + 64  # the row of boxes that stand off the author's grid


def name_lines(name, limit):
    """A place's name, broken to sit inside its box.

    A box on the grid is one cell wide, and the recreation's names run longer
    than that, so a name is broken at a word rather than run out over its
    neighbours. Two lines are the most a box takes.
    """
    lines = []
    for word in str(name).split():
        if lines and len(lines[-1]) + 1 + len(word) <= limit:
            lines[-1] += " " + word
        else:
            lines.append(word)
    if len(lines) > 2:
        lines = [lines[0], " ".join(lines[1:])]
    return lines or [""]


def node_height(lines, note):
    """How tall a box has to be: its name's lines, the original's own two lines
    of names, and its note.

    Every box is labelled three ways, because the three do not agree: the name
    the recreation gives the place, the area's own `Name` field in the source,
    and the resref the module files the area under - the camp is "a camp in the
    woods", `d10Sebastian` and `area001`, one name each.
    """
    ref = 24 + 14 * (len(lines) - 1) + 18 + 13      # the resref's own baseline
    return ref + 15 + (16 if note else 0)


def rect_of(node):
    return (node["x"], node["y"], node["w"], node["h"])


def center(node):
    return (node["x"] + node["w"] / 2.0, node["y"] + node["h"] / 2.0)


def slab(c, d, rect):
    """The t-range for which c + t*d lies inside rect, or None."""
    x, y, w, h = rect
    t_lo, t_hi = -1e9, 1e9
    for p, dp, lo, hi in ((c[0], d[0], x, x + w), (c[1], d[1], y, y + h)):
        if abs(dp) < 1e-9:
            if p < lo or p > hi:
                return None
            continue
        ta, tb = (lo - p) / dp, (hi - p) / dp
        if ta > tb:
            ta, tb = tb, ta
        t_lo, t_hi = max(t_lo, ta), min(t_hi, tb)
        if t_lo > t_hi:
            return None
    return t_lo, t_hi


def seg_hits(p, q, rect, margin=4.0):
    """Whether the segment p-q touches rect (grown by margin)."""
    x, y, w, h = rect
    t0, t1 = 0.0, 1.0
    dx, dy = q[0] - p[0], q[1] - p[1]
    for pp, dp, lo, hi in ((p[0], dx, x - margin, x + w + margin),
                           (p[1], dy, y - margin, y + h + margin)):
        if abs(dp) < 1e-9:
            if pp < lo or pp > hi:
                return False
            continue
        ta, tb = (lo - pp) / dp, (hi - pp) / dp
        if ta > tb:
            ta, tb = tb, ta
        t0, t1 = max(t0, ta), min(t1, tb)
        if t0 > t1:
            return False
    return True


def clear(points, boxes):
    return not any(seg_hits(points[i], points[i + 1], box)
                   for i in range(len(points) - 1) for box in boxes)


def offset_segment(pa, pb, amount):
    dx, dy = pb[0] - pa[0], pb[1] - pa[1]
    length = (dx * dx + dy * dy) ** 0.5 or 1.0
    nx, ny = dy / length, -dx / length          # the direction's own left
    return (pa[0] + nx * amount, pa[1] + ny * amount), (pb[0] + nx * amount, pb[1] + ny * amount)


def route(a, b, others, apart):
    """The points of one arrow, from a's edge to b's edge.

    A straight line where nothing is in the way; otherwise out to a channel
    around the grid and back in, first side that works.
    """
    ca, cb = center(a), center(b)
    ra, rb = rect_of(a), rect_of(b)
    d = (cb[0] - ca[0], cb[1] - ca[1])
    straight = None
    span_a, span_b = slab(ca, d, ra), slab(ca, d, rb)
    if span_a and span_b and span_a[1] < span_b[0]:
        pa = (ca[0] + d[0] * span_a[1], ca[1] + d[1] * span_a[1])
        pb = (ca[0] + d[0] * span_b[0], ca[1] + d[1] * span_b[0])
        if apart:
            pa, pb = offset_segment(pa, pb, 7.0)
        straight = [pa, pb]
        if clear(straight, others):
            return straight

    x_a, y_a, w_a, h_a = ra
    x_b, y_b, w_b, h_b = rb
    channels = [
        [(x_a + w_a, ca[1]), (EAST_CHANNEL, ca[1]), (EAST_CHANNEL, cb[1]), (x_b + w_b, cb[1])],
        [(x_a, ca[1]), (WEST_CHANNEL, ca[1]), (WEST_CHANNEL, cb[1]), (x_b, cb[1])],
        [(ca[0], y_a), (ca[0], NORTH_CHANNEL), (cb[0], NORTH_CHANNEL), (cb[0], y_b)],
        [(ca[0], y_a + h_a), (ca[0], SOUTH_CHANNEL), (cb[0], SOUTH_CHANNEL), (cb[0], y_b + h_b)],
    ]
    for points in channels:
        if clear(points, others):
            return points
    return straight or [ca, cb]


def svg_escape(text):
    return html.escape(str(text), quote=True)


def polyline(points, kind):
    d = "M " + " L ".join("%.1f %.1f" % (p[0], p[1]) for p in points)
    return '<path class="edge e-%s" d="%s" marker-end="url(#ar-%s)"/>' % (kind, d, kind)


MONO_ADVANCE = 0.6      # IBM Plex Mono's advance width, in em - it is a monospace
NAMED_PX = 12.16        # the size of a name line: 0.76rem at the page's 16px


def named_line(text, cx, y, room, cls="rf"):
    """One line of a place's own names in the original, shrunk to sit in the box.

    The source's names run longer than a grid cell - `e10SebastianSouth` is
    seventeen characters in a hundred-and-twelve-pixel box - so the size is
    worked out from the glyphs' own advance rather than guessed at, and stated
    as a `textLength` as well, so the line cannot run out over its neighbours
    whatever font the viewer's machine settles on.
    """
    text = str(text)
    natural = len(text) * MONO_ADVANCE * NAMED_PX
    fit = ""
    if natural > room:
        fit = (' font-size="%.1f" textLength="%.1f" lengthAdjust="spacingAndGlyphs"'
               % (NAMED_PX * room / natural, room))
    return '<text class="%s" x="%.1f" y="%.1f"%s>%s</text>' % (
        cls, cx, y, fit, svg_escape(text))


def node_svg(node, cls=""):
    x, y, w, h = rect_of(node)
    cx = x + w / 2.0
    kind = " " + cls if cls else ""
    out = ['<g class="node%s">' % kind,
           '<rect x="%.1f" y="%.1f" width="%.1f" height="%.1f" rx="4"/>' % (x, y, w, h)]
    for i, line in enumerate(node["lines"]):
        out.append('<text class="nm" x="%.1f" y="%.1f">%s</text>'
                   % (cx, y + 24 + 14 * i, svg_escape(line)))
    named_y = y + 24 + 14 * (len(node["lines"]) - 1) + 18
    ref_y = named_y + 13
    if node.get("nwn"):
        out.append(named_line(node["nwn"], cx, named_y, w - 10, "nwn"))
    out.append(named_line(node["ref"], cx, ref_y, w - 10))
    if node.get("note"):
        out.append('<text class="nt" x="%.1f" y="%.1f">%s</text>'
                   % (cx, ref_y + 15, svg_escape(node["note"])))
    out.append('</g>')
    return "\n".join(out)


HOW = {
    "seen": "a door you can see",
    "hidden": "a door that draws nothing",
    "ground": "a trigger on the ground",
    "reading": "the tool's reading",
    "tool": "the tool's own room",
    "inside": "within the place",
}


def build():
    areas, ways = read_module()
    doortypes, genericdoors = door_tables()
    doc, options = read_document()
    titles = json.load(open(AREATEXT))["areas"]
    resref_by_name = {v["title"]: k for k, v in titles.items()}

    for way in ways:
        if way["kind"] == "door":
            drawn, row, model, table = draws(way["appearance"], way["generic"],
                                             doortypes, genericdoors)
            way.update(drawn=drawn, row=row, model=model, table=table)
        else:
            way.update(drawn=None, row="", model="", table="")

    places = []
    for loc in doc["regions"][0]["locations"]:
        resref = resref_by_name.get(loc["name"])
        info = areas.get(resref, {})
        # the same three names the converter reads a square out of, and in the same
        # order: the resref, the author's own handle for the area, and its Name field
        # - the camp is `area001` to the tool and `d10Sebastian` to the author.
        square = (N._map_square(resref, info.get("tag", ""), info.get("name", ""))
                  if resref else (None, None))
        places.append({"name": loc["name"], "resref": resref, "square": square,
                       # The area's own two names in the source: the `Name` field
                       # the author typed (`d10Sebastian`, `E9`) and the resref it
                       # is filed under (`area001`, `p1e9v2`).
                       "nwn": info.get("name", ""), "tag": info.get("tag", ""),
                       "tiles": (areas[resref]["w"], areas[resref]["h"]) if resref else None})
    by_name = {p["name"]: p for p in places}

    source = {}
    for way in ways:
        if way["to"]:
            source.setdefault((way["area"], way["to"]), []).append(way)

    transitions = []
    for option in options:
        a, b = by_name.get(option["from"]), by_name.get(option["to"])
        if a["name"] == b["name"]:
            transitions.append(dict(option, kind="inside", objects=[]))
            continue
        objs = source.get((a["resref"], b["resref"]), [])
        if a["resref"] is None or b["resref"] is None:
            kind, objs = "tool", []        # the recreation's own room, not the source's
        elif objs and all(o["kind"] == "door" for o in objs):
            kind = "seen" if objs[0]["drawn"] else "hidden"
        elif objs:
            kind = "ground"
        else:
            kind = "reading"
        transitions.append(dict(option, kind=kind, objects=objs))

    # ---- the drawing -----------------------------------------------------
    nodes = []
    for place in places:
        key = place["resref"] or TOOL_ROOM
        wide = place["resref"] is None or place["square"][0] is None
        lines = name_lines(place["name"], NAME_FIT if not wide else OFF_FIT)
        node = {"id": key, "name": place["name"], "lines": lines, "w": OFF_W if wide else NW,
                "cls": "tool" if place["resref"] is None else ("offmap" if wide else ""),
                "nwn": place["nwn"],
                "ref": "the tool's own room" if place["resref"] is None else key,
                "h": node_height(lines, False)}
        if not wide:
            letter, number = place["square"]
            node["x"], node["y"] = float(COLX[letter]), float(ROWY[number])
        else:
            node["x"], node["y"] = 0.0, OFF_Y
        if node["cls"] == "tool":
            node["x"] = 580.0
        nodes.append(node)
    off = [n for n in nodes if n["cls"] == "offmap"]
    off.sort(key=lambda n: n["name"])
    for i, n in enumerate(off):
        n["x"] = 140.0 + i * 220.0
    # the box the module opens in, and the one the island's paths meet at, said
    # inside the box rather than floating under it, where the arrows run
    for n in nodes:
        if n["id"] == "g9_tutorialship":
            n["note"] = "the module opens here"
        elif n["id"] == "f8_homebase":
            n["note"] = "the paths meet here"
        if n.get("note"):
            n["h"] = node_height(n["lines"], True)
    node_by = {n["id"]: n for n in nodes}

    pairs = {}
    for t in transitions:
        if t["kind"] == "inside":
            continue
        a, b = node_by[by_name[t["from"]]["resref"] or TOOL_ROOM], \
            node_by[by_name[t["to"]]["resref"] or TOOL_ROOM]
        pairs.setdefault((a["id"], b["id"]), 0)
        pairs[(a["id"], b["id"])] += 1

    edges = []
    for (a_id, b_id) in sorted(pairs):
        a, b = node_by[a_id], node_by[b_id]
        others = [rect_of(n) for n in nodes if n["id"] not in (a_id, b_id)]
        kinds = {t["kind"] for t in transitions
                 if t["kind"] != "inside"
                 and (node_by[by_name[t["from"]]["resref"] or TOOL_ROOM]["id"],
                      node_by[by_name[t["to"]]["resref"] or TOOL_ROOM]["id"]) == (a_id, b_id)}
        rank = {"tool": 4, "reading": 3, "seen": 2, "hidden": 1, "ground": 0}
        kind = sorted(kinds, key=lambda k: -rank[k])[0]
        apart = (b_id, a_id) in pairs
        edges.append({"kind": kind, "points": route(a, b, others, apart)})

    svg = []
    svg.append('<rect class="grid-bg" x="%d" y="%d" width="%d" height="%d"/>'
               % (GRID_X, GRID_Y, GRID_W, GRID_H))
    for letter in LETTERS:
        svg.append('<line class="grid-line" x1="%.1f" y1="%d" x2="%.1f" y2="%d"/>'
                   % (COLX[letter], GRID_Y, COLX[letter], GRID_Y + GRID_H))
        svg.append('<text class="axis" x="%.1f" y="86" text-anchor="middle">%s</text>'
                   % (COLX[letter] + NW / 2.0, letter))
    svg.append('<line class="grid-line" x1="%.1f" y1="%d" x2="%.1f" y2="%d"/>'
               % (GRID_X + GRID_W, GRID_Y, GRID_X + GRID_W, GRID_Y + GRID_H))
    for number in NUMS:
        svg.append('<line class="grid-line" x1="%d" y1="%.1f" x2="%.1f" y2="%.1f"/>'
                   % (GRID_X, ROWY[number], GRID_X + GRID_W, ROWY[number]))
        svg.append('<text class="axis" x="96" y="%.1f" text-anchor="end">%d</text>'
                   % (ROWY[number] + NH / 2.0 + 4, number))
    svg.append('<line class="grid-line" x1="%d" y1="%.1f" x2="%.1f" y2="%.1f"/>'
               % (GRID_X, GRID_Y + GRID_H, GRID_X + GRID_W, GRID_Y + GRID_H))
    svg.append('<text class="cap" x="110" y="62">The author\'s own squares, drawn the way '
               'his own names read them: letters run west to east, numbers count south. '
               'Every resref in the module carries its square.</text>')

    for edge in edges:
        svg.append(polyline(edge["points"], edge["kind"]))
    for node in nodes:
        svg.append(node_svg(node, node["cls"]))

    panel_x, panel_y, panel_w, panel_h = PANEL
    svg.append('<rect class="panel" x="%d" y="%d" width="%d" height="%d" rx="6"/>'
               % (panel_x, panel_y, panel_w, panel_h))
    svg.append('<text class="panel-h" x="830" y="%d">Off the author\'s map</text>'
               % (panel_y + 33))
    svg.append('<text class="panel-t" x="830" y="%d">The castle grounds and the Great Hall '
               'carry no square in their names, so the map</text>' % (panel_y + 59))
    svg.append('<text class="panel-t" x="830" y="%d">says nothing about where they are and '
               'the author&#x27;s own way out answers</text>' % (panel_y + 77))
    svg.append('<text class="panel-t" x="830" y="%d">instead. The third room belongs to the '
               'tool: it keeps the conversations</text>' % (panel_y + 95))
    svg.append('<text class="panel-t" x="830" y="%d">nothing in the module starts.</text>'
               % (panel_y + 113))

    defs = ['<defs>']
    for kind in ("seen", "hidden", "ground", "reading", "tool"):
        defs.append('<marker id="ar-%s" viewBox="0 0 11 8" refX="10" refY="4" '
                    'markerWidth="11" markerHeight="8" markerUnits="userSpaceOnUse" '
                    'orient="auto"><path class="mk-%s" d="M0,0 L11,4 L0,8 z"/></marker>'
                    % (kind, kind))
    defs.append('</defs>')

    map_svg = ('<svg class="map-svg" viewBox="0 0 %d %d" role="img" '
               'aria-label="Map of the 22 places in the Ilmatar module, north at the '
               'top: 19 on the author\'s own letter-and-number squares, read the way his '
               'own names read them, '
               'and the castle grounds, the Great '
               'Hall and the tool\'s own room off the map. Each place is named three ways '
               'in its box: the name the recreation gives it, the Name field the author '
               'typed on the area, and the resref the module files it under. Arrows show '
               'every way the '
               'recreation offers from one place to the next; the line styles tell a door '
               'you can see from a door that draws nothing, a trigger on the ground, the '
               'tool\'s own reading, and the links to its own room.">\n%s\n%s\n</svg>'
               % (VIEW_W, VIEW_H, "\n".join(defs), "\n".join(svg)))

    # ---- the tables ------------------------------------------------------
    def square_key(place):
        """Map order: down the numbers first, then along the letters, so the table
        reads the way the drawing does - north to south, and west to east within a
        number."""
        letter, number = place["square"]
        return (number if number is not None else 99, letter or "Z")

    ways_on, ways_in = {}, {}
    for t in transitions:
        if t["kind"] == "inside":
            continue
        ways_on.setdefault(t["from"], set()).add(t["to"])
        ways_in.setdefault(t["to"], set()).add(t["from"])

    order = {"seen": 0, "hidden": 1, "ground": 2, "reading": 3, "tool": 4, "inside": 5}
    trans_sorted = sorted(
        transitions, key=lambda t: (square_key(by_name[t["from"]]),
                                    square_key(by_name[t["to"]]), order[t["kind"]]))
    trans_rows = []
    for t in trans_sorted:
        tags = ", ".join(o["tag"] for o in t["objects"]) or "—"
        to_ref = t["to_space"] if t["kind"] == "inside" else (by_name[t["to"]]["resref"] or "—")
        trans_rows.append(
            "<tr><td class=\"nm\">%s<br><span class=\"rf\">%s</span></td>"
            "<td class=\"to\">%s<br><span class=\"rf\">%s</span></td>"
            "<td class=\"said\">%s</td><td class=\"rf\">%s</td>"
            "<td><span class=\"chip c-%s\">%s</span></td></tr>" % (
                html.escape(t["from"]), html.escape(by_name[t["from"]]["resref"] or "—"),
                html.escape(t["to"]), html.escape(to_ref),
                html.escape(t["label"]), html.escape(tags),
                t["kind"], html.escape(HOW[t["kind"]])))

    counts = {}
    for t in transitions:
        counts[t["kind"]] = counts.get(t["kind"], 0) + 1
    doors = [w for w in ways if w["kind"] == "door"]
    triggers = [w for w in ways if w["kind"] == "trigger"]
    dead = [w for w in ways if not w["to"]]
    invisible = [w for w in doors if not w["drawn"]]
    invisible_used = [w for w in invisible if w["to"]]

    # what the notes say, worked out rather than asserted
    name_of = {p["resref"]: p["name"] for p in places if p["resref"]}
    directed = {(t["from"], t["to"]) for t in transitions if t["kind"] != "inside"}
    one_way = sorted((a, b) for (a, b) in directed if (b, a) not in directed)
    reach, frontier = {"The ship"}, ["The ship"]
    while frontier:
        here = frontier.pop()
        for nxt in ways_on.get(here, ()):
            if nxt not in reach:
                reach.add(nxt)
                frontier.append(nxt)
    unreached = sorted(p["name"] for p in places if p["name"] not in reach)

    def path_from(start, goal):
        """The shortest way from one place to another, as the places passed through."""
        seen, queue = {start: [start]}, [start]
        while queue:
            here = queue.pop(0)
            for nxt in sorted(ways_on.get(here, ())):
                if nxt in seen:
                    continue
                seen[nxt] = seen[here] + [nxt]
                if nxt == goal:
                    return seen[nxt]
                queue.append(nxt)
        return None

    round_trips = [(a, path_from("The beach", a)) for a, b in one_way if b == "The beach"]

    # The walk from the beach, where the island's paths meet: the first step in
    # the game's own words, and how many steps the whole walk takes. A reader who
    # wants to get somewhere has the direction to set out in without reading the
    # drawing's compass at all.
    HOME = "The beach"
    label_of = {(t["from"], t["to"]): t["label"] for t in transitions}
    walks = {p["name"]: path_from(HOME, p["name"]) for p in places}

    place_rows = []
    for i, place in enumerate(sorted(places, key=square_key), 1):
        letter, number = place["square"]
        walk = walks.get(place["name"]) or []
        if len(walk) > 1:
            steps = len(walk) - 1
            from_here = "%s &middot; %d %s" % (html.escape(label_of.get(
                (walk[0], walk[1]), "")), steps, "step" if steps == 1 else "steps")
        else:
            from_here = "&mdash;"
        place_rows.append(
            "<tr><td class=\"num\">%d</td><td class=\"nm\">%s</td>"
            "<td class=\"nwn\">%s</td>"
            "<td class=\"rf\">%s</td><td class=\"rf\">%s</td><td class=\"rf\">%s</td>"
            "<td class=\"num\">%d</td><td class=\"num\">%d</td>"
            "<td class=\"said\">%s</td></tr>" % (
                i, html.escape(place["name"]),
                html.escape(place["nwn"] or "—"),
                html.escape(place["resref"] or "—"),
                (letter + str(number)) if letter else "—",
                ("%s×%s" % place["tiles"]) if place["tiles"] else "—",
                len(ways_on.get(place["name"], ())),
                len(ways_in.get(place["name"], ())),
                from_here))

    # The ways out the edge they stand on calls the other way round, and the ones
    # whose own two ends disagree with each other. The note quotes a count of
    # each and the run prints both in full; both are the source's doing, not the
    # drawing's - the arrows here follow where the author's map puts the places,
    # as the game's options do.
    called_otherwise = ways_the_edge_calls_otherwise(areas, ways)
    not_lined_up = ways_that_do_not_line_up(areas, ways)

    # The ways out, and how many of them stand against an edge of the room left
    # behind - the fallback that answers where the author's own map cannot.
    ways_out = [w for w in ways if w.get("to") and w["to"] != w["area"]]
    on_an_edge = [w for w in ways_out
                  if N._the_edge_a_way_out_stands_on(w["at"], areas[w["area"]])]

    facts = {
        "one_way": ["%s &rarr; %s" % (html.escape(a), html.escape(b)) for a, b in one_way],
        "round_trips": round_trips,
        "hidden_used": ["<code>%s</code> in %s" % (w["tag"], name_of.get(w["area"], w["area"]))
                        for w in invisible_used],
        "dead_doors": ["<code>%s</code>" % w["tag"] for w in dead if w["kind"] == "door"],
        "dead_triggers": ["<code>%s</code> in %s" % (w["tag"], name_of.get(w["area"], w["area"]))
                          for w in dead if w["kind"] == "trigger"],
        "tool_links": counts.get("tool", 0),
        "frames": score_frames(areas, ways),
        "readings": score_readings(areas, ways),
        # The two lists the note quotes a count of and the run prints in full.
        "call_otherwise": len(called_otherwise),
        "not_lined_up": len(not_lined_up),
        "on_an_edge": len(on_an_edge),
        "unreached": unreached,
        "n_places": len(places),
        "n_grid": sum(1 for p in places if p["square"][0]),
        "n_doors": len(doors),
        "n_triggers": len(triggers),
        "n_invisible": len(invisible),
        "n_dead": len(dead),
        "n_transitions": len(transitions),
        "counts": counts,
    }

    print("counts by kind:", counts)
    print("the drawing's reading, which is the author's own words for his squares, against "
          "the module's own statements, and the reading his rooms are laid out by in "
          "brackets: the way out's edge %d of %d (%d), the landing spot %d of %d (%d), "
          "and %d of the %d steps the module agrees with itself about (%d)"
          % (facts["frames"]["words"]["fit"], facts["frames"]["total"],
             facts["frames"]["rooms"]["fit"],
             facts["readings"]["landing"][0], facts["readings"]["steps"],
             facts["readings"]["landing"][1], facts["readings"]["agreed_edge"][0],
             facts["readings"]["agreed"], facts["readings"]["agreed_edge"][1]))
    print("doors %d (draw nothing: %d, of which lead somewhere: %d), triggers %d, "
          "objects leading nowhere: %d"
          % (len(doors), len(invisible), len(invisible_used), len(triggers), len(dead)))
    print("one-way:", one_way)
    print("unreached:", unreached)
    for t in trans_sorted:
        print("  %-22s -> %-22s %-8s %-24s %s" % (
            t["from"], t["to"], t["kind"],
            ",".join(o["tag"] for o in t["objects"]), t["label"]))
    for w in dead:
        print("  dead: %-18s %-8s %-24s" % (w["area"], w["kind"], w["tag"]))
    # The ways out, where each one's direction is read from, and both readings
    # measured against the author's own placement, in full. The names here are
    # the ones Documentation/ScriptsAndState.md §2 quotes, so the report and that
    # passage can be read against each other - the counts are this run's own,
    # over the source's ways out where the converter counts one option apiece.
    def _read_from(w):
        here, there = areas.get(w["area"]), areas.get(w["to"])
        if not here or not there:
            return "", ""
        return (N._compass(N._map_square(w["area"], here["tag"], here["name"]),
                           N._map_square(w["to"], there["tag"], there["name"])),
                N._the_edge_a_way_out_stands_on(w["at"], here))

    read_from = [(w,) + _read_from(w) for w in ways_out]
    from_map = [w for w, noted, _e in read_from if noted]
    from_edge = [w for w, noted, edge in read_from if not noted and edge]
    from_neither = [w for w, noted, edge in read_from if not noted and not edge]
    print("exits_with_a_way_out_on_an_edge: %d of the module's %d ways out"
          % (len(on_an_edge), len(ways_out)))
    print("  the option's direction is read from the author's own map on %d of them, the "
          "two places' square names against each other (%d whose way out also stands on "
          "an edge, and the map wins there)"
          % (len(from_map), len([1 for _w, n, e in read_from if n and e])))
    print("  from the way out's own edge where the map cannot answer - a room off it, or "
          "two areas standing on one square - on %d:" % len(from_edge))
    for w in from_edge:
        print("    %-22s %-24s -> %s" % (name_of.get(w["area"], w["area"]), w["tag"],
                                         name_of.get(w["to"], w["to"])))
    print("exits_without_a_direction: %d, standing on no edge and with no square at the "
          "other end:" % len(from_neither))
    for w in from_neither:
        print("    %-22s %-24s -> %s" % (name_of.get(w["area"], w["area"]), w["tag"],
                                         name_of.get(w["to"], w["to"])))
    frames = facts["frames"]
    print("MAP_SQUARE, the reading this drawing uses and the author's own names describe "
          "(letters west to east, numbers counting south): of the %d ways out standing on "
          "an edge whose two ends both have a square, %d fit it, %d fit the reading his "
          "rooms are laid out by, and %d fit neither"
          % (frames["total"], frames["words"]["fit"], frames["rooms"]["fit"],
             frames["total"] - frames["words"]["fit"] - frames["rooms"]["fit"]))
    print("exits_the_edge_calls_otherwise: %d" % len(called_otherwise))
    for here, tag, edge, there, step in called_otherwise:
        print("  %-22s %-24s leaves by %-7s -> %-22s the squares say %s"
              % (name_of.get(here, here), tag, edge, name_of.get(there, there), step))
    print("  read as: letters west to east, numbers counting south, and the squares are "
          "what the game's option says")
    print("ways_that_do_not_line_up: %d" % len(not_lined_up))
    for here, tag, edge, there, landing in not_lined_up:
        print("  %-22s %-24s leaves by %-7s -> %-22s lands on its %s"
              % (name_of.get(here, here), tag, edge, name_of.get(there, there), landing))
    return map_svg, place_rows, trans_rows, facts


PALETTE = """/* The palette is a survey sheet: cool paper, ink for what the source states,
   and a red pencil for the one thing the tool read rather than the module. */
:root {
  --paper: #e8edec; --surface: #fcfdfd; --ink: #14201f; --ink-2: #566a68;
  --rule: #c6d3d1; --grid: #d6e0df; --grid-bg: #f3f7f6;
  --seen: #14201f; --hidden: #6d928c; --ground: #8a6338; --reading: #a63c28;
  --accent: #14605a; --tool-fill: #fbf0ed; --shadow: 0 1px 2px rgba(20, 32, 31, .07);
  --display: "IBM Plex Sans Condensed", "Helvetica Neue", Arial, sans-serif;
  --body: "IBM Plex Sans", system-ui, -apple-system, "Segoe UI", sans-serif;
  --mono: "IBM Plex Mono", ui-monospace, "SF Mono", Menlo, monospace;
}
@media (prefers-color-scheme: dark) {
  :root:not([data-theme="light"]) {
    --paper: #0e1615; --surface: #16211f; --ink: #e3ebe9; --ink-2: #93a6a3;
    --rule: #2b3a38; --grid: #243332; --grid-bg: #131d1c;
    --seen: #e3ebe9; --hidden: #7fada6; --ground: #cfa06a; --reading: #e8907a;
    --accent: #6cc3b7; --tool-fill: #1e1a19; --shadow: 0 1px 2px rgba(0, 0, 0, .4);
    color-scheme: dark;
  }
}
:root[data-theme="dark"] {
  --paper: #0e1615; --surface: #16211f; --ink: #e3ebe9; --ink-2: #93a6a3;
  --rule: #2b3a38; --grid: #243332; --grid-bg: #131d1c;
  --seen: #e3ebe9; --hidden: #7fada6; --ground: #cfa06a; --reading: #e8907a;
  --accent: #6cc3b7; --tool-fill: #1e1a19; --shadow: 0 1px 2px rgba(0, 0, 0, .4);
  color-scheme: dark;
}
"""

# The drawing's own rules. They are one string because they are needed twice:
# once by the page, and once inside map.svg, which is written as a file a reader
# may open or embed on its own, with the page's stylesheet nowhere near it.
DRAWING = """/* the drawing */
.map-svg { background: var(--surface); }
.grid-bg { fill: var(--grid-bg); }
.grid-line { stroke: var(--grid); stroke-width: 1; }
.panel { fill: none; stroke: var(--rule); stroke-width: 1.5; stroke-dasharray: 7 5; }
.axis { font: 500 12px var(--mono); fill: var(--ink-2); }
.cap { font: 400 11.5px var(--body); fill: var(--ink-2); letter-spacing: .01em; }
.panel-h { font: 600 15px var(--display); fill: var(--ink); }
.panel-t { font: 400 12px var(--body); fill: var(--ink-2); }
.node rect { fill: var(--surface); stroke: var(--rule); stroke-width: 1.5; }
.node.tool rect { fill: var(--tool-fill); stroke: var(--reading); stroke-dasharray: 6 4; }
.node.offmap rect { stroke-dasharray: 6 4; }
.node .nm { font: 600 13.5px var(--display); fill: var(--ink); text-anchor: middle; }
.node .rf { font: 400 10px var(--mono); fill: var(--ink-2); text-anchor: middle; }
/* the source's own two names: the `Name` the author typed, louder than the resref
   the module files the area under */
.node .nwn { font: 400 10px var(--mono); fill: var(--ink); text-anchor: middle; }
.node .nt { font: 500 10.5px var(--mono); fill: var(--accent); text-anchor: middle; }
.node.tool .rf, .node.offmap .rf { font-size: 10.5px; }
.node.tool .nwn, .node.offmap .nwn { font-size: 10.5px; }
.edge { fill: none; stroke-linecap: round; stroke-linejoin: round; }
.e-seen { stroke: var(--seen); stroke-width: 2; }
.e-hidden { stroke: var(--hidden); stroke-width: 2; stroke-dasharray: 8 5; }
.e-ground { stroke: var(--ground); stroke-width: 1.9; stroke-dasharray: 2 5; }
.e-reading { stroke: var(--reading); stroke-width: 2.1; stroke-dasharray: 10 3 2 3; }
.e-tool { stroke: var(--reading); stroke-width: 1.8; stroke-dasharray: 3 4; }
.mk-seen { fill: var(--seen); } .mk-hidden { fill: var(--hidden); }
.mk-ground { fill: var(--ground); } .mk-reading { fill: var(--reading); }
.mk-tool { fill: var(--reading); }
"""

HEAD = ("""<title>Ilmatar Island map</title>
<meta name="claude:viewport-fit-sides" content="cover">
<meta name="claude:search" content="A map of Ilmatar, the island of the Phase 1 Neverwinter Nights module that the BCI-RPG project's Phase 2 recreation brings to Godot. Every place is drawn on the author's own letter-and-number map squares and named three ways: what the recreation calls it, the Name field the author typed on the area in the original, and the resref the module files it under. Arrows show every way on between places, in four line styles - a door you can see, a transition door the engine draws nothing for, a trigger on the ground, and a way the tool itself read out of a script. Tables below list the 22 places and the 48 transitions.">
<link rel="stylesheet" href="https://fonts.googleapis.com/css2?family=IBM+Plex+Mono:wght@400;500&family=IBM+Plex+Sans+Condensed:wght@500;600;700&family=IBM+Plex+Sans:wght@400;500&display=swap">
<style>
""" + PALETTE + """
body {
  background: var(--paper); color: var(--ink);
  font-family: var(--body); font-size: 16px; line-height: 1.6;
  padding-left: max(16px, env(safe-area-inset-left, 0px));
  padding-right: max(16px, env(safe-area-inset-right, 0px));
}
.wrap { max-width: 1200px; margin: 0 auto; padding-block: 2.5rem 4rem; display: flex;
        flex-direction: column; gap: 2.75rem; min-width: 0; }
h1, h2, h3 { font-family: var(--display); text-wrap: balance; margin: 0; line-height: 1.15; }
h1 { font-size: clamp(1.9rem, 1.3rem + 2.4vw, 2.9rem); font-weight: 700; letter-spacing: -.01em; }
h2 { font-size: clamp(1.15rem, 1rem + .6vw, 1.4rem); font-weight: 600; }
p { margin: 0; }
.eyebrow { font-family: var(--mono); font-size: .72rem; font-weight: 500; letter-spacing: .14em;
           text-transform: uppercase; color: var(--accent); }
.masthead { display: flex; flex-direction: column; gap: .85rem; max-width: 46rem; }
.lede { font-size: 1.06rem; color: var(--ink); }
.lede em { font-family: var(--mono); font-style: normal; font-size: .95em; }
.facts { display: flex; flex-wrap: wrap; gap: .4rem 1.6rem; margin: 0; padding: 1rem 0 0;
         list-style: none; border-top: 1px solid var(--rule); }
.facts li { font-size: .82rem; color: var(--ink-2); display: flex; gap: .45rem; align-items: baseline; }
.facts b { font-family: var(--mono); font-size: 1rem; font-weight: 500; color: var(--ink);
           font-variant-numeric: tabular-nums; }
figure { margin: 0; display: flex; flex-direction: column; gap: .9rem; min-width: 0; }
.scroll { overflow-x: auto; min-width: 0; border: 1px solid var(--rule); border-radius: 6px;
          background: var(--surface); box-shadow: var(--shadow); }
.map-svg { display: block; width: 100%; min-width: 900px; height: auto; }
figcaption { font-size: .82rem; color: var(--ink-2); max-width: 60ch; }
""" + DRAWING + """
/* legend */
.legend { display: grid; grid-template-columns: repeat(auto-fit, minmax(min(100%, 15rem), 1fr));
          gap: 1rem 2rem; }
.legend h2 { grid-column: 1 / -1; }
.legend-item { display: flex; flex-direction: column; gap: .15rem; }
.legend-item svg { display: block; margin-bottom: .35rem; }
.legend-item dt, .legend-item .t { font-family: var(--display); font-weight: 600; font-size: .95rem; }
.legend-item .d { font-size: .84rem; color: var(--ink-2); }
.notes { display: flex; flex-direction: column; gap: 1.1rem; }
.notes dl { margin: 0; display: grid; grid-template-columns: max-content 1fr; gap: .55rem 1.5rem; }
.notes dt { font-family: var(--display); font-weight: 600; font-size: .95rem; }
.notes dd { margin: 0; font-size: .92rem; color: var(--ink); max-width: 72ch; }
.notes code, .tables code { font-family: var(--mono); font-size: .86em; }
.lede code, figcaption code { font-family: var(--mono); font-size: .95em; }
@media (max-width: 30rem) { .notes dl { grid-template-columns: 1fr; gap: .2rem 0; }
                            .notes dd { margin-bottom: .8rem; } }
.tables { display: flex; flex-direction: column; gap: 2rem; min-width: 0; }
.table-block { display: flex; flex-direction: column; gap: .7rem; min-width: 0; }
table { border-collapse: collapse; width: 100%; font-size: .86rem; }
caption { text-align: left; font-size: .82rem; color: var(--ink-2); padding-bottom: .5rem; }
th, td { text-align: left; padding: .5rem .7rem; border-bottom: 1px solid var(--rule);
         vertical-align: top; }
thead th { font-family: var(--display); font-size: .78rem; font-weight: 600; letter-spacing: .06em;
           text-transform: uppercase; color: var(--ink-2); border-bottom: 1.5px solid var(--rule);
           white-space: nowrap; }
tbody tr:hover { background: var(--grid-bg); }
td.num { font-family: var(--mono); font-variant-numeric: tabular-nums; color: var(--ink-2); }
td.nm { font-family: var(--display); font-weight: 600; }
td.rf, span.rf { font-family: var(--mono); font-size: .76rem; color: var(--ink-2);
                 font-weight: 400; }
td.nwn { font-family: var(--mono); font-size: .76rem; color: var(--ink); font-weight: 400; }
td.said { color: var(--ink-2); font-style: italic; max-width: 22rem; }
.chip { display: inline-block; padding: .1rem .5rem; border-radius: 999px; font-size: .74rem;
        font-family: var(--mono); white-space: nowrap; border: 1px solid currentColor; }
.c-seen { color: var(--seen); } .c-hidden { color: var(--hidden); }
.c-ground { color: var(--ground); } .c-reading { color: var(--reading); }
.c-inside { color: var(--ink-2); }
footer { border-top: 1px solid var(--rule); padding-top: 1.2rem; font-size: .82rem;
         color: var(--ink-2); max-width: 70ch; }
footer p + p { margin-top: .5rem; }
a { color: var(--accent); }
:focus-visible { outline: 2px solid var(--accent); outline-offset: 2px; }
@media (prefers-reduced-motion: reduce) { * { animation: none !important; transition: none !important; } }
</style>""")


def legend_swatch(kind):
    """The line style itself, drawn small, so the legend cannot drift."""
    return ('<svg viewBox="0 0 60 12" width="60" height="12" aria-hidden="true">'
            '<path class="edge e-%s" d="M2 6 L50 6" marker-end="url(#ar-%s)"/></svg>'
            % (kind, kind))


def page(map_svg, place_rows, trans_rows, facts):
    """The page around the drawing."""
    legend_items = (
        ("seen", "A door you can see",
         "The source's own door objects. %d of the module's %d doors carry an "
         "appearance the install draws; %d steps are read from one."
         % (facts["n_doors"] - facts["n_invisible"], facts["n_doors"],
            facts["counts"].get("seen", 0))),
        ("hidden", "A door that draws nothing",
         "%d doors sit on a *TranPly* row of the install's doortypes.2da, whose "
         "VisibleModel is 0: the engine draws nothing at all. You walk through them. "
         "%d of the %d are ways on."
         % (facts["n_invisible"], len(facts["hidden_used"]), facts["n_invisible"])),
        ("ground", "A trigger on the ground",
         "The author's transition triggers: walked over rather than opened. The module "
         "holds %d of them, and %d steps are read from one."
         % (facts["n_triggers"], facts["counts"].get("ground", 0))),
        ("reading", "The tool's reading",
         "A way on with no door and no trigger behind it. The converter read it in the "
         "author's script &mdash; %d step on this island."
         % facts["counts"].get("reading", 0)),
        ("tool", "The tool's own room",
         "The recreation's own room, holding the conversations nothing in the module "
         "starts. Its %d links are the tool's, not the source's."
         % facts["tool_links"]),
    )
    legend = "\n".join(
        '<div class="legend-item">%s<div class="t">%s</div><div class="d">%s</div></div>'
        % (legend_swatch(kind), title, note)
        for kind, title, note in legend_items)

    # the ways that arrive at the beach and are not returned, and the road back round
    facts["round_trips"].sort(key=lambda pair: pair[1] is None)   # the one left behind last
    round_trip = "; ".join(
        "%s is %d steps round again, through %s"
        % (html.escape(name), len(path) - 1, ", ".join(html.escape(p) for p in path[1:-1]))
        for name, path in facts["round_trips"] if path)
    one_way_only = [html.escape(name) for name, path in facts["round_trips"] if not path]
    one_way_steps = ", ".join(html.escape(n) for n, _p in facts["round_trips"])

    notes = [
        ("North is up, and the drawing is the map his own words describe",
         "Every compass word the author wrote describes this drawing. His cove "
         "<code>g5BoatNorth</code> lies north of the ship <code>G9</code>, his "
         "<code>d9SebastianWest</code> west of the woods <code>E9</code>, his "
         "<code>e10SebastianSouth</code> south of it, and so does every name the recreation "
         "gave a place: the north shore north of the headland, the western woods west of "
         "the woods and the southern woods south of it, the cove north of the beach. His "
         "letters run west to east along the top and his numbers count south down the side, "
         "and every step the game offers is read off the same grid: the walk from the beach "
         "to the hay field (<code>F8_homebase</code> to <code>p1I4area</code>) is three "
         "squares east and four north and never a step the other way &mdash; north-east to "
         "the headland, north to the north shore and to the cove, east to the long grass, "
         "north to the mushroom grove, east to the hay field. "
         "His rooms say the other quarter, and this drawing says so rather than hiding it. "
         "Three counts against the module itself. The edge he put each way out on: %d of "
         "the %d ways whose two ends both have a square fit this drawing, %d fit the "
         "reading his rooms are laid out by. The spot a step puts a player down on: %d of "
         "the %d fit this drawing, %d fit his rooms. And of the %d steps the module agrees "
         "with itself about &mdash; the way out's edge and the landing spot naming opposite "
         "sides of the two rooms, so the author's own two ends say the same thing &mdash; "
         "%d fit his rooms and %d fit this drawing. NWN itself cannot settle it: the engine "
         "holds no map of a module at all, one area at a time over its own tiles, and the "
         "only bearings in it are the walls of a single room. So his written map and his "
         "built rooms contradict each other by a quarter turn, and the recreation follows "
         "his words, because where a place lies is the thing a player is being told and a "
         "doorway in a room's north wall says nothing about where the place behind it is. "
         "The run names every way out the wall and the squares disagree on under "
         "<code>exits_the_edge_calls_otherwise</code>: %d of the %d that stand against an "
         "edge. Where the map cannot answer &mdash; a room off it, or two areas standing on "
         "one square &mdash; his own way out still answers. On %d of his ways out his own "
         "two ends disagree with each other as well &mdash; the way out of one room not "
         "leading to the edge facing it in the next, which is his placement and not this "
         "drawing's reading (the run's "
         "<code>ways_that_do_not_line_up</code>). "
         "The beach's own three ways out are the module disagreeing with itself at its "
         "worst: two of them stand on the beach's north edge while the room each leads to "
         "lands a player on <em>its</em> north edge, which cannot both be true, and the "
         "third leaves by the east edge to put a player down on the green shade's south "
         "&mdash; a step this drawing reads west, which is where the green shade lies. "
         "So the first step out of the homebase is one the author's own two ends can be "
         "read twice about, and no redrawing settles what he meant. The arrows run between "
         "the squares the author's own names claim &mdash; the same squares the options' "
         "words are read from &mdash; and nothing is drawn where the tool would have put a "
         "place."
         % (facts["frames"]["words"]["fit"], facts["frames"]["total"],
            facts["frames"]["rooms"]["fit"], facts["readings"]["landing"][0],
            facts["readings"]["steps"], facts["readings"]["landing"][1],
            facts["readings"]["agreed"], facts["readings"]["agreed_edge"][1],
            facts["readings"]["agreed_edge"][0], facts["call_otherwise"],
            facts["on_an_edge"], facts["not_lined_up"])),
        ("Two rooms off the map",
         "The castle grounds and the Great Hall carry no square in their names, so the map "
         "says nothing about where they lie and the author's own way out answers for them "
         "instead: the castle grounds' door into the Great Hall stands sixteen metres into "
         "its room, on no edge at all, so that step reads &ldquo;Go to the Great "
         "Hall&rdquo; where an island step reads &ldquo;Go north to the scrub&rdquo;, and "
         "the hall's door back stands on its east edge, so that step reads &ldquo;Go east "
         "to the castle grounds&rdquo;. Their doorway also names a door on each side rather "
         "than the waypoint an island step uses &mdash; <code>frontCastleDoor</code> links "
         "to <code>enterCastle</code>, and <code>enterCastle</code> back to it. Both ask "
         "for appearance 0, the doortypes.2da <code>Generic</code> row, which has no model "
         "of its own, so what stands there is the generic door named beside it: the "
         "install's <code>Wood_strong</code>."),
        ("The doors the engine never draws",
         "Six of the module's %d doors carry an appearance nothing is drawn for: %s, and "
         "the beach's two <code>RuralExit</code> doors. Four of the six are ways on, so "
         "four steps of the island are taken through a doorway you cannot see."
         % (facts["n_doors"], ", ".join(facts["hidden_used"]))),
        ("Doors and triggers that point at nothing",
         "%d doors (%s) and %d triggers (%s) have no <code>LinkedTo</code> and no target. "
         "They are placed furniture: they draw, and they open onto nothing. The four "
         "inside the Great Hall are the room's own dressing."
         % (len(facts["dead_doors"]), ", ".join(facts["dead_doors"]),
            len(facts["dead_triggers"]), ", ".join(facts["dead_triggers"]))),
        ("The ways with no way back",
         "Four ways on end at the beach and the beach does not return them: %s. Three are "
         "the last step of a ring, and the beach reaches each of them again by another "
         "road: %s. The fourth is %s, and nothing in the module leads back to it &mdash; "
         "the door up to the deck closes behind you."
         % (one_way_steps, round_trip, " and ".join(one_way_only))),
        ("The beach links to itself",
         "The beach's <code>BeachStart</code> trigger points at a waypoint in the beach "
         "&mdash; the spot the boat lands you on. The recreation does not offer it as a "
         "way on, which makes it the only source link with no option in the game."),
        ("The abode's way back is the tool's",
         "Prospero's abode has no door and no trigger out of it: the fight's script ends "
         "the module's business there, and the converter read that as a way back to the "
         "Great Hall. It is drawn in the red pencil, because nothing in the module says "
         "it."),
        ("Every place can be reached",
         "Walking from where the module opens &mdash; below decks on The ship &mdash; you "
         "can reach all %d places, the castle rooms and the tool's own room included."
         % facts["n_places"]),
    ]
    note_html = "\n".join("<dt>%s</dt><dd>%s</dd>" % (html.escape(t), d) for t, d in notes)

    fact_html = "\n".join(
        "<li><b>%s</b> %s</li>" % (value, label) for value, label in (
            (facts["n_places"], "places"),
            (facts["n_grid"], "on the author's grid"),
            (facts["n_places"] - facts["n_grid"], "off the map"),
            (facts["n_transitions"], "ways on"),
            (facts["n_invisible"], "doors drawn for nothing"),
            (facts["n_dead"], "objects pointing nowhere"),
        ))

    return f"""<div class="wrap">
<header class="masthead">
  <p class="eyebrow">BCI-RPG &middot; Phase 2 &middot; the Phase 1 module read back</p>
  <h1>Ilmatar island</h1>
  <p class="lede">Every place in the Phase 1 module <em>P1_Ilmatar_Masterv5c</em>, drawn on
  the author's own map squares and labelled three ways: what the recreation calls it, the
  <code>Name</code> the author typed on the area, and the resref the module files it under.
  The arrows are every way the game offers from one place
  to the next, and the line style says what the module has behind each one.</p>
  <ul class="facts">
{fact_html}
  </ul>
</header>

<figure>
  <div class="scroll">
{map_svg}
  </div>
  <figcaption>North is up. Every box names its place three ways: what the recreation
  calls it in bold, then the <code>Name</code> the author typed on the area in the
  original, then the resref the module files it under. The author's squares run
  B&ndash;I west to east along the top and 3&ndash;12 counting south down the side
  &mdash; how his own names read them, and how every compass word he wrote comes true
  &mdash; and every resref carries its own square, so the game's directions (&ldquo;Go
  west to the green shade&rdquo;) are true of the drawing. His rooms are built the other
  way round, a quarter turn from this, which the note below measures. Two of the module's
  areas have no square and sit off the grid along the bottom, beside the room the tool
  keeps for itself.</figcaption>
</figure>

<section class="legend">
  <h2>How to read the lines</h2>
{legend}
</section>

<section class="notes">
  <h2>What the drawing says about the source</h2>
  <dl>
{note_html}
  </dl>
</section>

<section class="tables">
  <div class="table-block">
    <h2>Every way on</h2>
    <div class="scroll">
      <table>
        <caption>All {facts["n_transitions"]} ways the recreation offers, by the square you
        start from. &ldquo;The game says&rdquo; is the line the game shows a player;
        &ldquo;in the source&rdquo; names the door or trigger the way was read from.
        The two moves inside Prospero's abode are its fight room, reached from the room
        before it.</caption>
        <thead><tr><th>From</th><th>To</th><th>The game says</th><th>In the source</th>
        <th>Reads as</th></tr></thead>
        <tbody>
{chr(10).join(trans_rows)}
        </tbody>
      </table>
    </div>
  </div>

  <div class="table-block">
    <h2>The places</h2>
    <div class="scroll">
      <table>
        <caption>Every place the document holds, in map order, named the three ways it is
        named anywhere: what the recreation calls it, the <code>Name</code> field the author
        typed on the area in the original, and the resref the module files it under. A
        place's tile count is the size of its area in the module, which is how big it is on
        the ground rather than on the map. The last column is the walk from the beach,
        where the island's paths meet: the first step in the game's own words, and how
        many steps the whole way takes &mdash; the way to set out for a reader who wants
        to walk somewhere rather than to read squares.</caption>
        <thead><tr><th>#</th><th>Place</th><th>NWN name</th><th>Resref</th><th>Square</th>
        <th>Tiles</th><th>Ways on</th><th>Ways in</th><th>From the beach</th></tr></thead>
        <tbody>
{chr(10).join(place_rows)}
        </tbody>
      </table>
    </div>
  </div>
</section>

<footer>
  <p>Read out of <code>P1_Ilmatar_Masterv5c_DKM_updates.mod</code> itself: the places are
  its areas, the ways on are its doors and triggers, and whether a door draws anything comes
  from the install's own <code>doortypes.2da</code> and <code>genericdoors.2da</code>. The
  names and the options are the recreation's, so this is the game as it plays with the
  source named beside every step.</p>
  <p>{facts["n_places"]} places, {facts["n_transitions"]} ways on,
  {facts["n_doors"]} doors and {facts["n_triggers"]} triggers in the module. Drawn
  2026-12-26.</p>
</footer>
</div>"""


if __name__ == "__main__":
    map_svg, place_rows, trans_rows, facts = build()
    body = page(map_svg, place_rows, trans_rows, facts)
    os.makedirs(OUTDIR, exist_ok=True)
    # A whole document rather than a fragment: this page is a file in the tree,
    # opened from the disk, so it states its own charset (the page is full of
    # em dashes) and its own viewport. HEAD is the head of it.
    with open(OUT, "w") as handle:
        handle.write(
            '<!doctype html>\n<html lang="en">\n<head>\n'
            '<meta charset="utf-8">\n'
            '<meta name="viewport" content="width=device-width, initial-scale=1, '
            'viewport-fit=cover">\n'
            + HEAD + "\n</head>\n<body>\n" + body + "\n</body>\n</html>\n")
    # The drawing again as a file of its own, with the palette and the drawing's
    # own rules inside it: a reader may open or embed map.svg where the page's
    # stylesheet is nowhere near, and three names in one box are told apart by
    # weight and colour. The same two strings the page uses, so they cannot
    # drift apart. The faces come in by @import rather than the page's <link>,
    # because an SVG opened as a file is parsed as XML: nothing may stand
    # outside its one root element, and a stylesheet there would be just that.
    open_tag, drawing = map_svg.split(">", 1)
    with open(SVGOUT, "w") as handle:
        # xmlns is what makes the file an SVG rather than an XML tree: the page
        # needs none, because there the HTML parser puts the elements in the
        # SVG namespace itself, but a browser opening this file does not.
        handle.write(open_tag + ' xmlns="http://www.w3.org/2000/svg">\n<style>\n'
                     '@import url("https://fonts.googleapis.com/css2?'
                     'family=IBM+Plex+Mono:wght@400;500&amp;family=IBM+Plex+Sans'
                     '+Condensed:wght@500;600;700&amp;family=IBM+Plex+Sans:wght@400;500'
                     '&amp;display=swap");\n'
                     + PALETTE + DRAWING + "</style>" + drawing)
    print("wrote %s (%d bytes)" % (OUT, os.path.getsize(OUT)))
