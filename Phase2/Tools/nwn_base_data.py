#!/usr/bin/env python3
"""Read a resource out of an installed Neverwinter Nights, rather than the module.

Why this exists
---------------
Two different things answer to "the game": the author's module, which
`nwn_to_module.py` reads out of `Phase1/*.mod` (`erf_resources`, one container of
the author's own files), and the *base game* it was built on - BioWare's
blueprints, 2das, item templates and script sources, which live in the install's
own archives and not in the module at all.

The difference decides what a recreation can honestly claim. A module is stock
parts arranged: its areas are tilesets, its creatures are BioWare blueprints
(`nw_dog`, `nw_gypmale`, `nw_waterhuge`), its monsters arrive from BioWare's
encounter blueprints, and its death, loot and combat behaviour is BioWare's
scripts running. What the author *wrote* is a much smaller set - his own scripts,
conversations and placements - and the run's report is about exactly that set. A
question about anything else ("does the elemental have loot?", "what does the
stock dog's description say?", "what does the engine do when a creature dies?")
is a question about the base game, and this tool is how to answer it from the
files instead of from memory.

Usage
-----
    python3 -I nwn_base_data.py <resref> [--type TYPE] [--data DIR] [--out FILE]
    python3 -I nwn_base_data.py <resref> --list

`<resref>` is the base game's own name for the resource (`nw_c2_default7`,
`des_crft_drop`, `nw_elementalhigh`). `--list` prints the types it ships under and
stops there, which is the first thing to do when a name is guessed rather than
known. A text resource (`.nss`, `.2da`, `.txt`) is printed; anything else is
summarised, and `--out` writes the bytes for another reader to take.

The data directory defaults to the Steam install below and can be given with
`--data` or `$NWN_DATA`.

What it reads
-------------
`data/*.key` (V1) indexes `data/*.bif`. The KEY header is 32 bytes - `"KEY V1  "`,
then BIFCount, KeyCount, OffsetToFileTable, OffsetToKeyTable, BuildYear, BuildDay
- its file entry is 12 bytes (size, name offset, name length, drives) and its key
entry 22 (resref[16], type u16, id u32). A BIF is a 20-byte header and a table of
16-byte variable-resource entries (id, offset, size, type). Both id fields pack
`(bif index << 20) | index within that bif`, but a BIF writes its own table row
by row as `(i << 20) | i`, so a lookup matches the low 20 bits and not the whole
word.

Where the answers are: `base_scripts.bif` holds every stock script, `.nss` source
and `.ncs` beside it (types 2009, 2010); `base_2da.bif` the 2das (2017);
`xp2_templates.bif` the creature, encounter and other blueprints (2027, 2040,
2025, ...); `lang/en/data/dialog.tlk` the strings a stock blueprint's name and
description are StrRefs into.

One worked example, from 2026-12-25: asked whether The southern woods' elemental
drops anything, this tool showed that `nw_waterhuge` and its kin carry no
`ItemList` and no `Gold`, that their `ScriptOnDeath` is the stock
`nw_c2_default7` whose source ends in `craft_drop_items(oKiller)` and generates no
treasure, and that `des_crft_drop.2da`'s row for every elemental appearance is
`****` - nothing, not even a crafting component.
"""

import argparse
import os
import struct
import sys

DEFAULT_DATA = os.environ.get(
    "NWN_DATA",
    os.path.expanduser("~/.steam/steam/steamapps/common/Neverwinter Nights/data"))

# The resource types this tool is asked about, by the number the key stores.
# Each row was checked against what this install actually ships: a GFF's own
# file type says what it is (`nw_door_stone` begins `UTD V3.2`, `x3_plc_treel017`
# `UTP V3.2`), so 2042 is UTD and 2044 UTP. An earlier version of this table was
# one slot out from 2041 on and read a door as a store; a table that names a
# resource wrongly is worse than one that says it does not know (BTD/BTP/BTM and
# DFT ship nothing here and are left in only because they are the numbers the
# slots are documented as).
RES_TYPE = {
    2009: "NSS", 2010: "NCS", 2012: "ARE", 2013: "SET", 2014: "IFO",
    2015: "BIC", 2016: "WOK", 2017: "2DA", 2018: "TLK", 2022: "TXI",
    2023: "GIT", 2025: "UTI", 2027: "UTC", 2029: "DLG", 2030: "ITP",
    2032: "UTT", 2033: "DDS", 2035: "UTS", 2036: "LTR", 2037: "GFF",
    2038: "FAC", 2040: "UTE", 2041: "BTD", 2042: "UTD", 2043: "BTP",
    2044: "UTP", 2045: "DFT", 2047: "GUI", 2050: "BTM", 2051: "UTM",
    2052: "INI", 2054: "TXT", 2056: "MDL", 2058: "UTW", 2060: "SSF",
    2064: "NDB",
}
# First name wins, so a name listed twice cannot hide the number it is read by.
TYPE = {}
for _number, _name in RES_TYPE.items():
    TYPE.setdefault(_name, _number)

# Types whose bytes are worth printing rather than summarising.
TEXT_TYPE = (2009, 2017, 2052, 2054, 2065)


def keys(dirpath):
    """Every resource the install indexes: [(resref, type, bif, index)].

    One key entry per resource, in the order the .key files list them, so a name
    shipped in two types (an .nss and its .ncs) appears twice and the caller
    chooses. A key that is not V1 is refused rather than misread: only V1 packs
    its ids this way.
    """
    out = []
    for name in sorted(os.listdir(dirpath)):
        if not name.lower().endswith(".key"):
            continue
        blob = open(os.path.join(dirpath, name), "rb").read()
        if blob[0:8] != b"KEY V1  ":
            raise ValueError("%s: not a V1 key (%r)" % (name, blob[0:8]))
        bif_count, key_count, file_off, key_off = struct.unpack("<4I", blob[8:24])
        files = []
        for i in range(bif_count):
            _size, name_off, name_len, _drives = struct.unpack(
                "<IIHH", blob[file_off + i * 12:file_off + i * 12 + 12])
            # The name is stored with Windows separators, relative to the data
            # directory, and only the last part is of any use here.
            files.append(blob[name_off:name_off + name_len]
                         .decode("latin-1").replace("\\", "/").rsplit("/", 1)[-1])
        for i in range(key_count):
            entry = blob[key_off + i * 22:key_off + i * 22 + 22]
            resref = entry[0:16].split(b"\x00")[0].decode("latin-1")
            res_type, res_id = struct.unpack("<HI", entry[16:22])
            bif = files[res_id >> 20] if res_id >> 20 < len(files) else ""
            out.append((resref, res_type, bif, res_id & 0xFFFFF))
    return out


def extract(bif_name, index, dirpath):
    """The bytes of resource `index` out of one .bif, or None."""
    with open(os.path.join(dirpath, bif_name), "rb") as handle:
        count, _fixed, table_off = struct.unpack("<3I", handle.read(20)[8:20])
        handle.seek(table_off)
        table = handle.read(count * 16)
        for i in range(count):
            entry = struct.unpack("<4I", table[i * 16:i * 16 + 16])
            if entry[0] & 0xFFFFF == index:
                handle.seek(entry[1])
                return handle.read(entry[2])
    return None


class Install:
    """One install's key table, read once and kept for lookup."""

    def __init__(self, dirpath=None):
        self.dirpath = dirpath or DEFAULT_DATA
        self.index = {}
        for resref, res_type, bif, index in keys(self.dirpath):
            # First wins: a later key does not override what an earlier one said.
            self.index.setdefault((resref.lower(), res_type), (bif, index))

    def types(self, resref):
        """The type numbers the install ships this resref under, sorted."""
        return sorted({res_type for rr, res_type in self.index
                       if rr == resref.lower()})

    def load(self, resref, res_type):
        """The bytes of one resource, by resref and type number or name."""
        if isinstance(res_type, str):
            res_type = TYPE[res_type.upper()]
        entry = self.index.get((resref.lower(), res_type))
        return extract(*entry, self.dirpath) if entry else None


def main(argv=None):
    ap = argparse.ArgumentParser(
        description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("resref", help="the base game's name for the resource")
    ap.add_argument("--type", default="",
                    help="the type to read (a name or number); default the first "
                         "text type it ships under")
    ap.add_argument("--data", default="", help="the install's data directory")
    ap.add_argument("--out", default="", help="write the bytes here instead")
    ap.add_argument("--list", action="store_true",
                    help="print the types it ships under, and nothing else")
    args = ap.parse_args(argv)

    install = Install(args.data or None)
    resref = args.resref.lower()
    types = install.types(resref)
    if not types:
        print("no such resource: %s" % resref, file=sys.stderr)
        return 1
    print("%s: %s" % (resref, ", ".join("%s (%d)" % (RES_TYPE.get(t, "?"), t)
                                        for t in types)))
    if args.list:
        return 0

    if args.type:
        wanted = int(args.type) if args.type.isdigit() else TYPE[args.type.upper()]
    else:
        wanted = next((t for t in types if t in TEXT_TYPE), types[0])
    data = install.load(resref, wanted)
    if data is None:
        print("%s: no bytes for type %d" % (resref, wanted), file=sys.stderr)
        return 1
    if args.out:
        with open(args.out, "wb") as handle:
            handle.write(data)
        print("wrote %d bytes to %s" % (len(data), args.out))
    elif wanted in TEXT_TYPE:
        sys.stdout.write(data.decode("latin-1"))
    else:
        print("%s bytes, starting %r" % (len(data), data[0:8]))
    return 0


if __name__ == "__main__":
    sys.exit(main())
