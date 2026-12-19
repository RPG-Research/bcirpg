#!/usr/bin/env python3
"""Convert a Neverwinter Nights Aurora module (.mod) into a BCI-RPG module document.

Why this exists
---------------
Phase 2c is "replicate the NWN Tempest adventure using our Toolset". The Phase 1
adventure survives as Aurora `.mod` files in `Phase1/`, but a bcirpg module is a
JSON document (`Game/.../modules/*.json`). This tool does that conversion, and is
meant to be re-run whenever the source module changes, rather than hand-copied.

Usage
-----
    python3 nwn_to_module.py <input.mod> <output.json> \
        [--module-id Module_Demo_004_Tempestia] [--system D20] [--region Ilmatar]
        [--check]

`--check` re-runs the game's own document rules (ModuleDocument.gd) over what was
written, so a broken document is caught here instead of at play time.

What it maps
------------
    NWN                                   bcirpg module document
    ------------------------------------  ----------------------------------------
    one ARE area                          one location (name = area tag)
    one DLG dialogue                      one location (name = dialogue resref)
    a DLG Entry (an NPC line)             a space, action ShowText, text = the line
    a DLG Reply (a player choice)         an option on that space; its label is the
                                          reply text, its goto the space the reply
                                          leads to
    a reply with no follow-up entry       an option to the dialogue's end space
    module travel                         a "Travel" location whose hub space offers
                                          a ChangeLocation portal per destination

The source's own gaps, carried through rather than papered over
----------------------------------------------------------------
* NWN areas carry **no prose** - an ARE has 42 fields and none is a description,
  because the original player looked at a 3D scene. Area locations therefore get
  an empty description and a synthesised one-line hub text.
* 13 dialogue `Text` fields are genuinely empty in the source (strref
  0xFFFFFFFF, length 0). A space may hold an empty text, but an option's label
  may not be empty, so those get `[Continue]`. Every substitution is reported.
"""
from __future__ import annotations

import argparse
import json
import struct
import sys
from collections import Counter

# ---------------------------------------------------------------- GFF / ERF

BYTE, CHAR, WORD, SHORT, DWORD, INT, DWORD64, INT64, FLOAT, DOUBLE = range(10)
CEXOSTRING, RESREF, CEXOLOCSTRING, VOID, STRUCT, LIST = range(10, 16)

END_SCRIPT_PLACEHOLDER = "nw_walk_wp"          # fired when a conversation ends
EMPTY_LINE_TEXT = "…"                     # a space may hold an empty text
CONTINUE_LABEL = "[Continue]"                  # a label may not be empty


class Gff:
    """A BioWare GFF file (the format behind .dlg, .are, .utc, .uti)."""

    def __init__(self, data: bytes):
        self.d = data
        self.filetype = data[0:4].decode("latin1")
        (self.struct_off, self.struct_count, self.field_off, self.field_count,
         self.label_off, self.label_count, self.fdata_off, self.fdata_count,
         self.find_off, self.find_count, self.lind_off, self.lind_count) = \
            struct.unpack("<12I", data[8:56])

        self.labels = [data[self.label_off + i * 16:self.label_off + i * 16 + 16]
                       .split(b"\x00")[0].decode("latin1")
                       for i in range(self.label_count)]
        self.fields = [struct.unpack("<III", data[self.field_off + i * 12:self.field_off + i * 12 + 12])
                       for i in range(self.field_count)]
        # Struct array: (type, BYTE offset into the field-index array, field count)
        self.structs = [struct.unpack("<III", data[self.struct_off + i * 12:self.struct_off + i * 12 + 12])
                        for i in range(self.struct_count)]

        # FieldIndicesCount and ListIndicesCount are BYTE sizes, not element counts.
        def u32arr(off, nbytes):
            return list(struct.unpack("<%dI" % (nbytes // 4), data[off:off + nbytes])) if nbytes else []
        self.find = u32arr(self.find_off, self.find_count)
        self.lind = u32arr(self.lind_off, self.lind_count)

    # -- primitives ------------------------------------------------------
    def _locstring(self, off):
        """CExoLocString. Returns the first language's text, or "" if it is a TLK
        reference we cannot resolve (the .tlk is not in the module)."""
        _total, strref, count = struct.unpack("<III", self.d[off:off + 12])
        if count > 32:
            return ""
        pos, best = off + 12, ""
        for _ in range(count):
            _lang, length = struct.unpack("<II", self.d[pos:pos + 8])
            pos += 8
            text = self.d[pos:pos + length].decode("latin1")
            pos += length
            if not best:
                best = text
        return best

    def _cexostring(self, off):
        length = struct.unpack("<I", self.d[off:off + 4])[0]
        return self.d[off + 4:off + 4 + length].decode("latin1")

    def _resref(self, off):
        return self.d[off + 1:off + 1 + self.d[off]].decode("latin1")

    # -- navigation ------------------------------------------------------
    def value(self, field_idx):
        t, _lab, dat = self.fields[field_idx]
        if t in (BYTE, CHAR, WORD, SHORT, DWORD, INT):
            return dat
        if t == FLOAT:
            return struct.unpack("<f", struct.pack("<I", dat))[0]
        # String data lives in the FieldData section; offsets are relative to it.
        off = self.fdata_off + dat
        if t == CEXOSTRING:
            return self._cexostring(off)
        if t == RESREF:
            return self._resref(off)
        if t == CEXOLOCSTRING:
            return self._locstring(off)
        if t == STRUCT:
            return self.struct(dat)
        return None

    def struct(self, idx):
        _t, dat, cnt = self.structs[idx]
        start = dat // 4
        out = {}
        for i in range(cnt):
            fi = self.find[start + i]
            out.setdefault(self.labels[self.fields[fi][1]], []).append(fi)
        return StructView(self, out)

    def list_structs(self, field_idx):
        """A LIST field's structs. The ListIndices array packs each list end to
        end, every list starting with a DWORD holding its own element count."""
        if self.fields[field_idx][0] != LIST:
            return []
        off = self.fields[field_idx][2] // 4
        n = self.lind[off]
        return [self.struct(self.lind[off + 1 + i]) for i in range(n)]


class StructView:
    def __init__(self, gff: Gff, fields):
        self.gff, self.fields = gff, fields

    def get(self, label, default=""):
        fis = self.fields.get(label)
        return self.gff.value(fis[0]) if fis else default

    def items(self, label):
        fis = self.fields.get(label)
        return self.gff.list_structs(fis[0]) if fis else []


def erf_resources(path):
    """Every resource in an ERF/MOD container: (resref, magic, bytes)."""
    b = open(path, "rb").read()
    n = struct.unpack("<i", b[16:20])[0]
    ko = struct.unpack("<i", b[24:28])[0]
    ro = struct.unpack("<i", b[28:32])[0]
    out = []
    for i in range(n):
        o = ko + i * 24
        resref = b[o:o + 16].split(b"\x00")[0].decode("latin1")
        off, size = struct.unpack("<ii", b[ro + i * 8:ro + i * 8 + 8])
        out.append((resref, b[off:off + 4].decode("latin1", "replace").strip(), b[off:off + size]))
    return out


# ---------------------------------------------------------------- reading

def read_dialogue(data):
    """A .dlg as {entries, replies, starting, end_scripts}.

    Entries are the NPC lines; replies the player's choices. A reply's target is
    an entry index, or None where the conversation ends.
    """
    g = Gff(data)
    root = g.struct(0)
    raw_entries = root.items("EntryList")
    raw_replies = root.items("ReplyList")

    replies = []
    for r in raw_replies:
        replies.append({
            "text": str(r.get("Text") or "").strip(),
            "script": str(r.get("Script") or "").strip(),
            "targets": [lk.get("Index", -1) for lk in r.items("EntriesList")
                        if isinstance(lk.get("Index"), int)],
        })

    entries = []
    for e in raw_entries:
        targets = []
        for lk in e.items("RepliesList"):
            idx = lk.get("Index")
            if isinstance(idx, int) and 0 <= idx < len(raw_replies):
                targets.append(idx)
        entries.append({
            "text": str(e.get("Text") or "").strip(),
            "script": str(e.get("Script") or "").strip(),
            "speaker": str(e.get("Speaker") or "").strip(),
            "replies": targets,
        })

    starting = [lk.get("Index") for lk in root.items("StartingList")
                if isinstance(lk.get("Index"), int) and 0 <= lk.get("Index") < len(entries)]
    end_scripts = [s for s in (str(root.get("EndConversation") or "").strip(),
                               str(root.get("EndConverAbort") or "").strip())
                   if s and s != END_SCRIPT_PLACEHOLDER]
    return {"entries": entries, "replies": replies, "starting": starting,
            "end_scripts": end_scripts}


def read_area(data):
    g = Gff(data)
    root = g.struct(0)
    return {"tag": str(root.get("Tag") or "").strip(),
            "name": str(root.get("Name") or "").strip(),
            "resref": str(root.get("ResRef") or "").strip(),
            "tileset": str(root.get("Tileset") or "").strip()}


def read_creature(data):
    g = Gff(data)
    root = g.struct(0)
    return {"first_name": str(root.get("FirstName") or "").strip(),
            "tag": str(root.get("Tag") or "").strip()}


# ---------------------------------------------------------------- building

def _unique(name, taken, fallback):
    """Region and location names are matched by display name, so they must be
    unique - and unique case-insensitively, which is how the game compares them."""
    name = (name or fallback).strip() or fallback
    key = name.upper()
    if key not in taken:
        taken.add(key)
        return name, False
    n = 2
    while ("%s (%d)" % (name, n)).upper() in taken:
        n += 1
    out = "%s (%d)" % (name, n)
    taken.add(out.upper())
    return out, True


def build_module(source_path, module_id, system, region_name, resources):
    """Turn the parsed resources into a module document plus a report."""
    report = {
        "areas": [], "dialogues": [], "creatures": [],
        "empty_entry_texts": 0, "empty_reply_labels": 0,
        "renamed_locations": [], "multi_target_replies": 0,
        "unreachable_entries": 0, "items_not_converted": 0,
    }

    areas, dialogues, creatures, items = [], [], [], []
    for resref, magic, data in resources:
        try:
            if magic == "ARE":
                a = read_area(data)
                a["resref"] = a["resref"] or resref
                areas.append(a)
            elif magic == "DLG":
                d = read_dialogue(data)
                d["resref"] = resref
                dialogues.append(d)
            elif magic == "UTC":
                creatures.append(read_creature(data) | {"resref": resref})
            elif magic == "UTI":
                items.append(resref)
        except Exception as ex:                       # a malformed resource
            report.setdefault("failed_resources", []).append("%s (%s): %s" % (resref, magic, ex))

    areas.sort(key=lambda a: a["resref"])
    dialogues.sort(key=lambda d: d["resref"])
    creatures.sort(key=lambda c: c["resref"])

    taken = set()
    travel_name, travel_renamed = _unique("Travel", taken, "Travel")
    region_display, _ = _unique(region_name, taken, "Region")

    # Naming: region and location by display name, space by id.
    locations = []
    travel = {"name": travel_name, "description":
              "Where the adventure's parts are gathered. The original had no such place: "
              "NWN joined its areas with doors, which a text module cannot copy.",
              "spaces": []}

    # -- one location per area, each a room with a way back to Travel
    area_entries = []
    for a in areas:
        loc_name, renamed = _unique(a["tag"] or a["resref"], taken, a["resref"])
        if renamed:
            report["renamed_locations"].append(loc_name)
        # Space ids are unique across the whole document, not per location
        # (ModuleDocument.gd keeps one ids dict), so they carry their location.
        slug = loc_name.replace(" ", "_")
        hub_id = "%s_hub" % slug
        exit_id = "%s_leave" % slug
        travel_space_id = "to_%s" % slug
        travel["spaces"].append({
            "id": travel_space_id, "action": "ChangeLocation",
            "action_params": [region_display, loc_name, hub_id],
            "text": "", "options": [{"label": "Go", "goto": "start"}],
        })
        loc = {
            "name": loc_name,
            "description": "",     # NWN stores no prose for an area
            "spaces": [
                {"id": hub_id, "action": "ShowText", "action_params": [],
                 "text": "You are in %s." % loc_name,
                 "options": [{"label": "Leave", "goto": exit_id}]},
                {"id": exit_id, "action": "ChangeLocation",
                 "action_params": [region_display, travel_name, "start"],
                 "text": "", "options": [{"label": "Leave", "goto": hub_id}]},
            ],
        }
        locations.append(loc)
        area_entries.append((a, loc_name, hub_id))

    # -- one location per dialogue; its spaces are the NPC's lines
    dialogue_entries = []
    for d in dialogues:
        loc_name, renamed = _unique(d["resref"], taken, d["resref"])
        if renamed:
            report["renamed_locations"].append(loc_name)
        prefix = d["resref"]
        end_id = "%s_end" % prefix
        exit_id = "%s_exit" % prefix

        def space_id(i):
            return "%s_e%02d" % (prefix, i)

        spaces = []
        reached = set()
        for i, e in enumerate(d["entries"]):
            text = e["text"]
            if not text:
                report["empty_entry_texts"] += 1
                text = EMPTY_LINE_TEXT
            options = []
            if e["replies"]:
                for ri in e["replies"]:
                    r = d["replies"][ri]
                    label = r["text"] or CONTINUE_LABEL
                    if not r["text"]:
                        report["empty_reply_labels"] += 1
                    targets = [t for t in r["targets"] if 0 <= t < len(d["entries"])]
                    if len(targets) > 1:
                        report["multi_target_replies"] += 1
                    if targets:
                        for n, t in enumerate(targets):
                            reached.add(t)
                            options.append({
                                "label": label if n == 0 else "%s (%d)" % (label, n + 1),
                                "goto": space_id(t),
                            })
                    else:
                        options.append({"label": label, "goto": end_id})
            else:
                options.append({"label": "Say nothing more.", "goto": end_id})
            spaces.append({"id": space_id(i), "action": "ShowText", "action_params": [],
                           "text": text, "options": options})

        report["unreachable_entries"] += sum(1 for i in range(len(d["entries"])) if i not in reached)

        spaces.append({
            "id": end_id, "action": "ShowText", "action_params": [],
            "text": "The conversation ends.",
            "options": [{"label": "Take your leave.", "goto": exit_id}],
        })
        spaces.append({
            "id": exit_id, "action": "ChangeLocation",
            "action_params": [region_display, travel_name, "start"],
            "text": "", "options": [{"label": "Leave", "goto": end_id}],
        })

        first = d["starting"][0] if d["starting"] else 0
        travel_space_id = "to_%s" % prefix
        travel["spaces"].append({
            "id": travel_space_id, "action": "ChangeLocation",
            "action_params": [region_display, loc_name, space_id(first)],
            "text": "", "options": [{"label": "Go", "goto": "start"}],
        })
        locations.append({"name": loc_name, "description": "", "spaces": spaces})
        dialogue_entries.append((d, loc_name, space_id(first)))

    # -- the hub: every destination offered as an option that fires a portal
    hub_options = []
    for a, loc_name, hub_id in area_entries:
        hub_options.append({"label": "%s (area)" % loc_name,
                            "goto": "to_%s" % loc_name.replace(" ", "_")})
    for d, loc_name, _first in dialogue_entries:
        hub_options.append({"label": "%s (conversation)" % loc_name,
                            "goto": "to_%s" % loc_name.replace(" ", "_")})
    if not hub_options:
        hub_options = [{"label": "There is nowhere to go.", "goto": "start"}]
    travel["spaces"].insert(0, {
        "id": "start", "start": True, "action": "ShowText", "action_params": [],
        "text": "The Tempest. Choose where to go; every place in the original module is listed here.",
        "options": hub_options,
    })
    locations.insert(0, travel)

    report["areas"] = [a["resref"] for a in areas]
    report["dialogues"] = [d["resref"] for d in dialogues]
    report["creatures"] = ["%s (%s)" % (c["first_name"], c["tag"]) for c in creatures if c["first_name"]]
    report["items_not_converted"] = len(items)

    doc = {
        "version": "module-schema-draft-1",
        "module": module_id,
        "system": system,
        "_notes": [
            "Converted from %s by Phase2/Tools/nwn_to_module.py." % source_path,
            "Phase 1 of this project built The Tempest as a Neverwinter Nights module; "
            "this is that adventure in the bcirpg module format.",
            "NWN areas carry no prose, so area locations have an empty description and a "
            "synthesised hub line. The dialogue is the original text.",
            "Empty dialogue lines in the source became %r for text and %r for a label." %
            (EMPTY_LINE_TEXT, CONTINUE_LABEL),
        ],
        "regions": [{"name": region_display,
                     "description": "The island of the Phase 1 Neverwinter Nights adventure.",
                     "locations": locations}],
        "items": {"item_definitions": []},
    }
    return doc, report


# ---------------------------------------------------------------- checking

def check_module(doc):
    """The rules gamePlay/ModuleDocument.gd enforces, so a bad document fails
    here rather than in the middle of play.

    Returns (errors, caveats). Errors are what the game would refuse. Caveats
    pass validation but will misbehave at runtime - the important one being a
    goto that names a space in another location: the document validator keeps a
    single ids dict across the whole module and accepts it, but at play time
    Game.get_node_by_name() searches only the current location's spaces and
    silently falls back to that location's first space.
    """
    errors, caveats = [], []
    if not isinstance(doc, dict):
        return ["the document is not an object"], []
    for key in ("version", "module", "system", "regions", "items"):
        if key not in doc:
            errors.append("%s: missing" % key)

    ids = {}                 # space id -> "region/location" that holds it, globally
    gotos = []               # (path, goto)
    starts = []
    location_of = {}         # space id -> location key, to spot cross-location gotos

    for r_i, region in enumerate(doc.get("regions", [])):
        rp = "regions[%d]" % r_i
        if not isinstance(region, dict):
            errors.append(rp + ": not an object")
            continue
        if not isinstance(region.get("name"), str) or not region["name"]:
            errors.append(rp + ".name: missing or not a non-empty string")
        if "description" in region and not isinstance(region["description"], str):
            errors.append(rp + ".description: not a string")
        for l_i, loc in enumerate(region.get("locations", [])):
            lp = rp + ".locations[%d]" % l_i
            if not isinstance(loc, dict):
                errors.append(lp + ": not an object")
                continue
            if not isinstance(loc.get("name"), str) or not loc["name"]:
                errors.append(lp + ".name: missing or not a non-empty string")
            if "description" in loc and not isinstance(loc["description"], str):
                errors.append(lp + ".description: not a string")
            loc_key = "%s / %s" % (region.get("name", ""), loc.get("name", ""))
            for s_i, sp in enumerate(loc.get("spaces", [])):
                spl = lp + ".spaces[%d]" % s_i
                if not isinstance(sp, dict):
                    errors.append(spl + ": not an object")
                    continue
                sid = sp.get("id")
                if not isinstance(sid, str) or not sid:
                    errors.append(spl + ".id: missing or not a non-empty string")
                elif sid in ids:
                    errors.append(spl + ".id: duplicate space id '%s' (already in %s)"
                                  % (sid, ids[sid]))
                else:
                    ids[sid] = loc_key
                    location_of[sid] = loc_key
                action = sp.get("action")
                if not isinstance(action, str) or not action:
                    errors.append(spl + ".action: missing or not a non-empty string")
                if not isinstance(sp.get("action_params"), list):
                    errors.append(spl + ".action_params: missing or not an array")
                if not isinstance(sp.get("text"), str):
                    errors.append(spl + ".text: missing or not a string")
                if sp.get("start"):
                    starts.append(sid or spl)
                opts = sp.get("options")
                if not isinstance(opts, list):
                    errors.append(spl + ".options: missing or not an array")
                    continue
                for o_i, o in enumerate(opts):
                    op = "%s.options[%d]" % (spl, o_i)
                    if not isinstance(o, dict):
                        errors.append(op + ": not an object")
                        continue
                    if not isinstance(o.get("label"), str) or not o["label"]:
                        errors.append(op + ".label: missing or not a non-empty string")
                    if not isinstance(o.get("goto"), str) or not o["goto"]:
                        errors.append(op + ".goto: missing or not a non-empty string")
                    else:
                        gotos.append((op, o["goto"], loc_key))
                if action == "TestAbilityCheck" and len(sp.get("action_params") or []) < 2:
                    errors.append(spl + ".action_params: TestAbilityCheck requires 2 parameters")
                if action == "AbilityCheck_Conditional":
                    if len(sp.get("action_params") or []) < 2:
                        errors.append(spl + ".action_params: AbilityCheck_Conditional requires 2 parameters")
                    if len(opts) < 2:
                        errors.append(spl + ".options: AbilityCheck_Conditional requires 2 options")

    for path, goto, loc_key in gotos:
        if goto not in ids:
            errors.append("%s.goto: unknown space '%s'" % (path, goto))
        elif location_of.get(goto) != loc_key:
            caveats.append("%s.goto: '%s' is in %s, not in %s; at play time this falls "
                           "back to the current location's first space"
                           % (path, goto, location_of.get(goto), loc_key))

    if not starts:
        errors.append("no space is marked start, so the module cannot open")
    if len(starts) > 1:
        caveats.append("%d spaces are marked start (%s); the module opens at the first found"
                       % (len(starts), ", ".join(str(s) for s in starts)))

    # ChangeLocation's parameters must name a real region, location and space.
    by_region = {r.get("name", "").upper(): r for r in doc.get("regions", [])
                 if isinstance(r, dict)}
    for r_i, region in enumerate(doc.get("regions", [])):
        if not isinstance(region, dict):
            continue
        for l_i, loc in enumerate(region.get("locations", [])):
            if not isinstance(loc, dict):
                continue
            for s_i, sp in enumerate(loc.get("spaces", [])):
                if not isinstance(sp, dict) or sp.get("action") != "ChangeLocation":
                    continue
                params = sp.get("action_params") or []
                spl = "regions[%d].locations[%d].spaces[%d]" % (r_i, l_i, s_i)
                if len(params) != 3:
                    errors.append(spl + ".action_params: ChangeLocation requires 3 parameters")
                    continue
                reg = by_region.get(str(params[0]).upper())
                if reg is None:
                    errors.append(spl + ": region '%s' does not exist" % params[0])
                    continue
                target = None
                for l2 in reg.get("locations", []):
                    if isinstance(l2, dict) and l2.get("name", "").upper() == str(params[1]).upper():
                        target = l2
                if target is None:
                    errors.append(spl + ": location '%s' is not in region '%s'"
                                  % (params[1], params[0]))
                    continue
                if not any(isinstance(s2, dict) and s2.get("id", "").upper() == str(params[2]).upper()
                           for s2 in target.get("spaces", [])):
                    errors.append(spl + ": space '%s' is not in '%s'" % (params[2], params[1]))
    return errors, caveats


# ---------------------------------------------------------------- entry point

def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__,
                                 formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("source", help="the .mod (or .erf) to convert")
    ap.add_argument("output", help="the module .json to write")
    ap.add_argument("--module-id", default="Module_Demo_004_Tempestia")
    ap.add_argument("--system", default="D20", help="the system every number is written in")
    ap.add_argument("--region", default="Ilmatar", help="the region's display name")
    ap.add_argument("--check", action="store_true", help="validate the document after writing")
    args = ap.parse_args(argv)

    resources = erf_resources(args.source)
    kinds = Counter(m for _r, m, _d in resources)
    doc, report = build_module(args.source, args.module_id, args.system, args.region, resources)

    with open(args.output, "w") as f:
        json.dump(doc, f, indent=2)
        f.write("\n")

    locs = doc["regions"][0]["locations"]
    spaces = sum(len(l["spaces"]) for l in locs)
    print("wrote %s" % args.output)
    print("  source: %d resources %s" % (len(resources), dict(kinds)))
    print("  regions: 1   locations: %d   spaces: %d" % (len(locs), spaces))
    print("  areas: %d   dialogues: %d   creatures: %d" % (
        len(report["areas"]), len(report["dialogues"]), len(report["creatures"])))
    print("  substituted: %d empty lines, %d empty labels"
          % (report["empty_entry_texts"], report["empty_reply_labels"]))
    if report["renamed_locations"]:
        print("  renamed for uniqueness: %s" % ", ".join(report["renamed_locations"]))
    if report["multi_target_replies"]:
        print("  replies leading to more than one entry: %d" % report["multi_target_replies"])
    if report["unreachable_entries"]:
        print("  entries no reply reaches: %d" % report["unreachable_entries"])
    if report["items_not_converted"]:
        print("  item blueprints not converted (items subschema): %d" % report["items_not_converted"])
    for problem in report.get("failed_resources", []):
        print("  FAILED resource: %s" % problem)

    if args.check:
        errors, caveats = check_module(doc)
        if errors:
            print("  CHECK FAILED (%d):" % len(errors))
            for e in errors[:40]:
                print("     %s" % e)
            return 1
        print("  check: ok - matches the game's document rules")
        if caveats:
            print("  caveats (%d) - valid, but will misbehave at play time:" % len(caveats))
            for c in caveats[:10]:
                print("     %s" % c)
    return 0


if __name__ == "__main__":
    sys.exit(main())
