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
    one DLG dialogue                      one conversation definition in the
                                          "conversations" section; a space's
                                          choice starts one by naming it, and the
                                          game expands its entries into the spaces
                                          of the location that offers it; one
                                          nothing starts goes to "Unplaced
                                          conversations"
    a DLG Entry (an NPC line)             an entry of the definition: text = the
                                          line, and no action unless the line's
                                          own script did something (the game shows
                                          a line stating none, as ShowText does)
    a DLG Reply (a player choice)         an option on the entry; its label is the
                                          reply text, its goto the entry the reply
                                          leads to
    a reply with no follow-up entry       an option with no goto: the end of the
                                          talk, and the game takes the player back
                                          to the space it was entered from
    module travel                         a choice whose goto names the
                                          destination location's hub space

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
import os
import re
import struct
import sys
from collections import Counter

# Where hand-written area text is looked for when none is named on the command
# line. It sits beside this tool rather than beside the module it describes:
# the game lists every .json in its modules directory as a module, so a sidecar
# kept there would be offered to a player as one.
DEFAULT_AREA_TEXT = os.path.join(os.path.dirname(os.path.abspath(__file__)),
                                 "nwn_area_text.json")

# And the same for the words this tool writes itself, about a thing the author
# described with nothing. The original's items are described by the base game
# rather than by this module - a stock item's blueprint names a line in the
# game's shared text table instead of spelling it out, and that line is
# BioWare's writing about BioWare's adventure - and this tool reads the module
# and not the installation, so no such line is reachable. A stock thing the
# author described with nothing would then reach a player as a name and no more,
# which is thinner than the original played. What a player is shown instead is
# what this tool can say for itself, in the module's voice, kept here where the
# author can rewrite it.
DEFAULT_ITEM_TEXT = os.path.join(os.path.dirname(os.path.abspath(__file__)),
                                 "nwn_item_text.json")

# ---------------------------------------------------------------- GFF / ERF

BYTE, CHAR, WORD, SHORT, DWORD, INT, DWORD64, INT64, FLOAT, DOUBLE = range(10)
CEXOSTRING, RESREF, CEXOLOCSTRING, VOID, STRUCT, LIST = range(10, 16)

END_SCRIPT_PLACEHOLDER = "nw_walk_wp"          # fired when a conversation ends
EMPTY_LINE_TEXT = "…"                     # a space may hold an empty text
CONTINUE_LABEL = "[Continue]"                  # a label may not be empty

# The source's own words about the machine it ran on. NWN's engine opens a map on
# 'M' and an inventory on 'I', and this play has neither key nor either screen, so
# a sentence telling the player to press one is about the original's interface
# rather than about the adventure. The sentence is dropped and the drop reported;
# the author's own words either side of it stand. Written out rather than matched
# by pattern, because the module uses the word for other things - "the woods
# continue to press around you" - and a rule reaching those would be a rule for
# whatever happens to mention a key.
KEYS_THE_PLAY_HAS_NOT = (
    "To open your map, press 'M' and press 'I' to open up your inventory.",
)

# An entry whose whole line is an instruction for the machine the original ran on.
# The table above takes a sentence out and leaves the entry standing, which is
# right where the author said other things beside it - Trinculo's "Why yes I can."
# is his own and stays. These are the entries that say nothing else: the entry
# goes, and every link that led to it closes over it, a run of them followed to
# the first entry that stands or to nowhere, which is the talk ending where the
# run does. An entry with more than one way on is left alone and the run names it,
# since closing over it would mean taking one of its branches and losing the
# other.
#
# Written out rather than matched by pattern, for the reason given above: what
# these lines have in common is that the author was instructing a player in NWN's
# own screens, and a rule for reading that would reach any line that happened to
# mention a mouse. Keyed by the conversation and the position of the entry in it,
# as GIVEN_BY_THE_WORDS is.
LINES_THE_PLAY_HAS_NOT = {
    # Sebastian's lesson, and all three steps of it: "First, go into your
    # inventory and make sure that you have weapons equipped into your weapon
    # slot." / "Then after making sure you have equipped it, then you right click
    # on the thing you want to attack and select the "fight" option." / "If you
    # can use spells, you can also cast a spell on things that you want as well,
    # just right click and select the "cast spell" option". What is left of his
    # lesson is his own, and it is the why: "It's more of a last resort than
    # anything else. It's important to know how to defend yourself."
    "p1_g1_tut_sebtin": {3, 4, 5},
    # The module's own how-to-play, and the whole of it: "Here is how you speak
    # to people: you can click on them using the Left Mouse button, or Right Click
    # on them and find the "Talk" option." Nothing in the source starts this
    # conversation - the converter keeps it in its Unplaced conversations room for
    # exactly that reason - so the entry going leaves a conversation with no
    # entries, and the conversation goes with it. The line the author wrote is in
    # the .mod and in the source walk; the run and the module's notes say it went.
    "p1_g9_tut_trin": {0},
}

# What the play says where the source taught the original's own machine, keyed by
# the conversation and the position of the entry whose reply it answers. It is put
# between that reply and where the reply led, which is where a narration entry
# goes and for the same reason: what the player is being told is not a word of the
# author's, and it stands on the way to what answers them.
#
# The words are this tool's writing and not the author's, which the module's own
# notes say (build_module, _notes) and the run names every one of
# (report["lessons_the_play_teaches"]). They are here because the instruction the
# author wrote at this spot was how to work the machine he was writing for: this
# play is played with two keys, and has no inventory screen and no right-click
# menu, so his lesson is one a player of this play cannot follow, and the play's
# own lesson stands where his stood.
#
# Each row is (the id the entry is named by, its words). The ids are named rather
# than numbered, as a narration entry's are, so that a re-run of this tool names
# the same entry again however the dialogue's lines moved.
LESSONS_THE_PLAY_TEACHES = {
    "p1_g1_tut2_trink": {1: (
        # Trinculo has just said he can teach the player something, which is
        # where the author put the map and inventory keys. The four things a
        # player of this play has to know, in the order they need them: the two
        # keys, what a room offers, what a fight offers, and the row of the
        # game's own buttons along the top (TwoKeyInterface.md).
        ("lesson_tab_and_enter",
         "Tab moves and Enter chooses; that is the whole of it. Tab walks you "
         "from one thing to the next, and Enter takes whatever you have walked "
         "to."),
        ("lesson_a_room",
         "The ways on, and the people worth speaking to, are written under what a "
         "place says of itself. Walk to the one you want and press Enter, and you "
         "will go there, or say your say."),
        ("lesson_a_fight",
         "If it comes to blows the fight takes the list over. Your turn gives you "
         "a move and one thing to do with it - Attack, or Hide, or Dodge - and "
         "Flee if you have a mind to leave. It is over when one of you has had "
         "enough."),
        ("lesson_the_screens",
         "The row along the top is the game and not the world. Save writes this "
         "down and stops it here; History reads back what has happened; Settings "
         "is how it looks; and Menu sets the play aside without ending it - "
         "Single player will offer it back to you."),
    )},
}

# The source's own slips of the pen, as its author left them: a word misspelt, a
# comma where a full stop belongs, and one word that is a word either way. The
# original was written in a toolset that underlined nothing, and this is what
# came of it. Written out rather than matched by pattern, the way the table above
# is, because the wrong words are ordinary ones - "tel", "dualist" - and a rule
# for them would reach anything that happened to spell them that way.
#
# Each row is (the source's words, this play's words, whether the source's words
# are the whole of a line). The third is for the one slip that opens a line the
# author got right: "Thank you," is the katana's, and "Thank you, TRINCULO." is
# Trinculo's own and right as it stands, so only a line that is the two words
# alone is mended.
TYPOS_MENDED = (
    ("What can you tel me about Prospero?", "What can you tell me about Prospero?", False),
    ("Thank you,", "Thank you.", True),
    ("quite the dualist", "quite the duelist", False),
    # The rest are the same slips, found by reading the whole document's words
    # rather than the lines a player had complained about: a word with a letter
    # short ("shab"), a letter wrong ("foward", "enfuriated"), a letter the ear
    # supplies and the hand does not ("voilence"), and one line where a word is
    # left in from a first draft ("What do truth do you seek"). "shab isle" is
    # one sentence the module says four times, in the two conversations that
    # describe the island, so mending it mends all four.
    ("shab isle", "shabby isle", False),
    ("foward", "forward", False),
    ("enfuriated", "infuriated", False),
    ("voilence", "violence", False),
    ("What do truth do you seek", "What truth do you seek", False),
)

# Where a sentence ends, for the break closed below: after one of these a source
# line's own break is a line the author chose, and anywhere else it is where his
# editor's window ended.
SENTENCE_ENDS = ".!?…"

# The events a script on a thing would start its conversation from: a door's
#   failed open or its click while open, a placeable's use. Nothing else plays a
#   Conversation field, so a thing with none of these set carries a line the
#   original never spoke.
STARTER_EVENTS = ("OnUsed", "OnClick", "OnFailToOpen", "OnAreaTransitionClick")

# A creature's own numbers, as the module's own palette writes them: where it
#   stands in the faction table, its six D&D abilities, and its hit points and
#   challenge rating. Read off both the placement and the blueprint it was placed
#   from, because the placement is what the author changed and the blueprint is
#   what he left alone (see read_creature, _creature_catalogue). Nothing else a
#   creature carries - its AC, its saving throws, its skill ranks, its feats - is
#   read: the play has no use for them yet, and a number carried and unread is a
#   number nothing can be checked against.
CREATURE_NUMBERS = ("FactionID", "Str", "Dex", "Con", "Int", "Wis", "Cha",
                    "HitPoints", "CurrentHitPoints", "ChallengeRating")

# The events a script can be attached to on a creature: the source's own field
#   names, on a placement and on the blueprint it was placed from alike. Every
#   one of them is read, and read for one reason only - so that the run can say
#   which of them nothing reads (report["creature_scripts_not_read"], see
#   CREATURE_SCRIPTS). A script this tool has no reading for is a thing the
#   source did that the document does not, and the whole point of reading the
#   field is that it is named rather than passed over in silence.
#
#   A field the struct does not carry reads as "" and is dropped (pick), which is
#   the usual case: a creature is placed with a handful of its events set and
#   NWN's own defaults on the rest.
CREATURE_EVENTS = ("ScriptSpawn", "ScriptHeartbeat", "ScriptOnNotice",
                   "ScriptSpellAt", "ScriptAttacked", "ScriptDamaged",
                   "ScriptDeath", "ScriptUserDefine", "ScriptRested",
                   "ScriptOnBlocked", "ScriptDialogue", "ScriptEndDialogue")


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
    """A .dlg as {entries, replies, starting, starting_scripts, end_scripts}.

    Entries are the NPC lines; replies the player's choices. A reply's target is
    an entry index, or None where the conversation ends.

    Every link is read with the script that guards it, because every link may
    carry one. The original offers a conversation's openings in order and the
    engine plays the first whose guard passes, so the name of the guard is part
    of where a conversation opens (see _conversation_openings); and a way on
    inside the conversation - a line offering a reply, a reply leading to an
    entry - may be guarded the same way, so `entries[i]["reply_guards"]` stands
    beside `entries[i]["replies"]` and `replies[i]["target_guards"]` beside
    `replies[i]["targets"]` (see _the_condition_of_links).
    """
    g = Gff(data)
    root = g.struct(0)
    raw_entries = root.items("EntryList")
    raw_replies = root.items("ReplyList")

    replies = []
    for r in raw_replies:
        targets, target_guards = [], []
        for lk in r.items("EntriesList"):
            idx = lk.get("Index")
            if isinstance(idx, int):
                targets.append(idx)
                #The guard is the link's Active script, which the engine runs to ask
                #whether this way out of the reply is open.
                target_guards.append(str(lk.get("Active") or "").strip())
        replies.append({
            "text": str(r.get("Text") or "").strip(),
            "script": str(r.get("Script") or "").strip(),
            "targets": targets,
            "target_guards": target_guards,
        })

    entries = []
    for e in raw_entries:
        targets, target_guards = [], []
        for lk in e.items("RepliesList"):
            idx = lk.get("Index")
            if isinstance(idx, int) and 0 <= idx < len(raw_replies):
                targets.append(idx)
                target_guards.append(str(lk.get("Active") or "").strip())
        entries.append({
            "text": str(e.get("Text") or "").strip(),
            "script": str(e.get("Script") or "").strip(),
            "speaker": str(e.get("Speaker") or "").strip(),
            "replies": targets,
            "reply_guards": target_guards,
        })

    starting, starting_scripts = [], []
    for lk in root.items("StartingList"):
        idx = lk.get("Index")
        if isinstance(idx, int) and 0 <= idx < len(entries):
            starting.append(idx)
            starting_scripts.append(str(lk.get("Active") or "").strip())
    end_scripts = [s for s in (str(root.get("EndConversation") or "").strip(),
                               str(root.get("EndConverAbort") or "").strip())
                   if s and s != END_SCRIPT_PLACEHOLDER]
    return {"entries": entries, "replies": replies, "starting": starting,
            "starting_scripts": starting_scripts, "end_scripts": end_scripts}


# How much ground one tile of an area covers. Width and Height count tiles, and
# everything placed in the area states its position in metres, so the two are
# read against each other here (_the_way_out_is_on_an_edge).
TILE_METRES = 10.0


def read_area(data):
    g = Gff(data)
    root = g.struct(0)
    return {"tag": str(root.get("Tag") or "").strip(),
            "name": str(root.get("Name") or "").strip(),
            "resref": str(root.get("ResRef") or "").strip(),
            "tileset": str(root.get("Tileset") or "").strip(),
            #The box the area was built on, in metres: its Width and Height
            #count tiles of ten metres each. It is the one thing about an
            #area's shape the module states, and it is what a way out's own
            #position is read against (_the_way_out_is_on_an_edge).
            "width": float(root.get("Width") or 0) * TILE_METRES,
            "height": float(root.get("Height") or 0) * TILE_METRES,
            # What the area's sky is set to. The chances are percentages, so a
            # hundred is rain that is always falling and twenty is rain that
            # comes and goes; wind is a strength rather than a chance.
            "is_night": int(root.get("IsNight") or 0),
            "chance_rain": int(root.get("ChanceRain") or 0),
            "chance_snow": int(root.get("ChanceSnow") or 0),
            "chance_lightning": int(root.get("ChanceLightning") or 0),
            "wind_power": int(root.get("WindPower") or 0)}


def _where(struct, x_field, y_field):
    """Where in its area a placed object stands, in metres, as (x, y).

    A door states X and Y; a trigger and a waypoint state XPosition and
    YPosition. A GFF holds only what was set, so an object missing either field
    comes back as None rather than as a zero standing in for a place it is not.
    """
    x, y = struct.get(x_field), struct.get(y_field)
    if not isinstance(x, (int, float)) or not isinstance(y, (int, float)):
        return None
    return (float(x), float(y))


def _creature_events(struct):
    """The scripts a creature carries, by the source's own field name.

    Read off a blueprint and off the placement alike, and read for the one thing
    CREATURE_EVENTS is read for: naming what nothing reads. A field the struct
    does not carry is left out rather than written as an empty string, so what
    comes back is what the module actually set.
    """
    return {key: struct.get(key).strip() for key in CREATURE_EVENTS
            if isinstance(struct.get(key), str) and struct.get(key).strip()}


def read_creature(data):
    """A creature blueprint (.utc): what the module itself says a person is.

    The counterpart of read_item, and read for the same reason: guard001 is
    Sebastian, authored, with his name and the dialogue he carries, and no area
    places him - a script is supposed to - so the blueprint is the only place the
    module defines him. An area's Creature List holds what the author changed
    about the creature it placed, which is why the fields read here are the
    blueprint's own and the placement's are read off the placement.
    """
    g = Gff(data)
    root = g.struct(0)
    numbers = {}
    for key in CREATURE_NUMBERS:
        value = root.get(key)
        if isinstance(value, (int, float)) and not isinstance(value, bool):
            numbers[key] = value
    return _creature_events(root) | {
            "first_name": str(root.get("FirstName") or "").strip(),
            "tag": str(root.get("Tag") or "").strip(),
            "description": str(root.get("Description") or "").strip(),
            #A blueprint carries the conversation its creature is placed with: the
            #instance in an area holds only what the author changed about it, so a
            #creature spawned by a script is known by its blueprint or not at all.
            "conversation": str(root.get("Conversation") or "").strip(),
            #And its numbers, on the same terms: a .utc the module ships is the
            #author's own creature, and one it does not ship is NWN's own
            #palette, which is why _creature_catalogue reads the numbers off the
            #placements too (CREATURE_NUMBERS).
            "numbers": numbers}


def read_factions(data):
    """The module's faction table (its .fac): what each faction ID is called.

    Returned as {id: {"name": str, "parent": id}}, which is how the toolset's
    own faction editor lists them - the module's own "Repute" resource, the only
    faction table a module has. The table is what says which faction means
    "hostile": the names are the toolset's own (Hostile, Commoner, an author's
    own Prospero), and a creature placed in a faction that is one of those, or a
    child of one, is a creature the module means a player to fight - read rather
    than assumed, because the IDs are the module's own numbering and this tool
    cannot know that 10 is a child of 1 without being told (see _hostile_factions).
    """
    root = Gff(data).struct(0)
    factions = {}
    for index, entry in enumerate(root.items("FactionList")):
        parent = entry.get("FactionParentID")
        factions[index] = {
            "name": str(entry.get("FactionName") or "").strip(),
            #An unused parent is 0xFFFFFFFF, which is "no parent" rather than a
            #  faction anything could be a child of.
            "parent": parent if isinstance(parent, int) and 0 <= parent < 0xFFFFFFFF
                      else None,
        }
    return factions


# What the module's own faction table calls the faction a player fights: the
#   toolset gives every module this one by default, and the module under
#   conversion names it in its own .fac rather than in any file this tool reads
#   by name.
HOSTILE_FACTION_NAME = "Hostile"


def read_item(data):
    """An item blueprint (.uti): what the module itself says a thing is.

    The blueprint is the module's own definition of an item - its identity, and
    what an aura or a plot flag would be - and every placement of it in an area
    names it by resref. The name is read here as well as off the placements,
    because a blueprint need not be placed to be defined: the castle key is
    shipped for a lock to name as what opens it, and never put in a room. What
    nothing places and nothing names is dropped rather than carried
    (_prune_to_what_is_named).

    Its property list is read here too, and the base item the properties are
    written against: what makes a ring worth +1 to armour class is the
    PropertiesList, and which of the two files carries it is the module's
    business - NWN's own ring states it on the blueprint and on every instance an
    area placed alike, and a module's own .uti need not be placed at all.
    """
    root = Gff(data).struct(0)
    return {"tag": str(root.get("Tag") or "").strip(),
            "name": str(root.get("LocalizedName") or "").strip(),
            "description": str(root.get("Description") or "").strip(),
            "plot": bool(root.get("Plot")),
            "cost": _a_number(root, "Cost"),
            "base_item": read_base_item(root),
            "properties": read_properties(root)}


def read_base_item(struct):
    """The number of the base item an item is made from (NWN's baseitems.2da).

    The source's only word for what a thing fundamentally is: a ring, a potion,
    a suit of armour. Read as a number and left that way, because the table it
    indexes is NWN's data file and not this module's (SLOTS_BY_BASE_ITEM).
    """
    value = struct.get("BaseItem")
    return value if isinstance(value, int) and not isinstance(value, bool) else None


def read_properties(struct):
    """An item's own property list, as the source writes it.

    NWN keeps an item's magic in a PropertiesList, and an entry is a set of
    numbers: `PropertyName` indexes itempropdef.2da and says what the property
    is, `Subtype` refines it (iprp_acmodtype.2da for an armour bonus, which says
    whether the bonus dodges, armours or deflects), `CostTable` and `CostValue`
    index iprp_costtable.2da for what the property is worth, and two parameters
    carry whatever the property needs spelled out.

    Read off a blueprint and off a placement alike, because which of the two
    holds it is the module's business rather than the format's: this module's
    stock ring states its bonus on the blueprint, and an area that places a
    stock blueprint states it again on the instance it placed.
    """
    properties = []
    for entry in struct.items("PropertiesList"):
        properties.append({"name": _a_number(entry, "PropertyName"),
                           "subtype": _a_number(entry, "Subtype"),
                           "cost_table": _a_number(entry, "CostTable"),
                           "cost": _a_number(entry, "CostValue"),
                           "param1": _a_number(entry, "Param1"),
                           "param1_value": _a_number(entry, "Param1Value")})
    return properties


def _a_number(struct, label):
    """A GFF field that is a number, or None where the struct does not carry it."""
    value = struct.get(label)
    return value if isinstance(value, int) and not isinstance(value, bool) else None


# The item properties this tool reads, by the number the source writes them under
# (NWN's itempropdef.2da). Row 1 is "Armor", which the game itself shows as
# "Armor Bonus:" - a thing that makes its wearer harder to hit - and its
# CostValue is how many points of it there are. Row 15 is "Cast Spell", which is
# a potion's whole magic and whose Subtype names the spell (HEALING_BY_SPELL,
# SAID_BY_SPELL).
# Every other property number is reported rather than read, so the next one is
# visible instead of silent.
ARMOUR_BONUS_PROPERTY = 1
CAST_SPELL_PROPERTY = 15


# What a Cast Spell property that heals means to the play, by the row its
# Subtype indexes in iprp_spells.2da.
#
# The play resolves one effect - Health (Game._apply_use) - and the source states
# healing in the source's own hit points: dice rolled at the spell's caster
# level, or for Heal every point the target has lost. The play's Health is a
# percentile pool (0-100, Game._heal's health_max), so the amount is carried
# twice, the way every level in an item is (ItemSchemas.md §6): the source's
# notation in `raw`, and the number the game reads in `backend`, in percentile
# points of Health.
#
# The backend is the spell's own hit points read as points of that pool: Cure
# Light Wounds' 1D8+5 comes to 10, Cure Moderate Wounds' 2D8+10 to 19, and
# Heal, which restores every hit point the target has lost, to the whole pool
# (100, and never past health_max). Those three cover every healing potion this
# module ships; a spell this table has no reading for carries no effect, and if
# SAID_BY_SPELL has no words for it either it is reported rather than guessed
# at, the rule every property number follows.
#
# The fourth potion module 004 ships casts Special_Alcohol_Beer, which lowers
# Intelligence for a while: the play keeps IN among its thirteen capabilities
# but applies no effect but Health, and measures no time, so nothing would know
# when to undo the decrease (ItemSchemas.md §11 q29). It carries words here and
# no effect.
#
# Keyed by number rather than by the spell's name for the reason
# TENTHS_BY_BASE_ITEM is: the names live in NWN's data files
# (iprp_spells.2da's Cure_Light_Wounds, Cure_Moderate_Wounds, Heal,
# Special_Alcohol_Beer), which a conversion is not given.
HEALING_BY_SPELL = {
    66: {"raw": "1D8+5", "backend": 10},     # Cure_Light_Wounds
    69: {"raw": "2D8+10", "backend": 19},    # Cure_Moderate_Wounds
    139: {"raw": "100", "backend": 100},     # Heal, every point the target lost
}


# What a spell says drinking it feels like, by the same Subtype, written on the
# use as its success message (uses[].description.success).
#
# These are this tool's own words, as `drink` (VERBS_BY_KIND), the names table
# (NAMES) and the lines this tool writes over a thing it was given no words for
# (ITEM_TEXT) are: places where the author wrote nothing and the module still
# has to say something. The source states no success message for a potion: its
# blueprint's words are about the bottle, and what the engine says when one is
# drunk is the base game's
# - the beer's impact script speaks straight out of the shared text table
# (strref 10499, "*Burp*") - which is the engine's interface and stays out of a
# module, the way the rest of it does (ItemSchemas.md §11 q30). Nothing here is
# the author's writing, so every line is said plainly and can be changed in the
# toolset like any other use text.
#
# The beer says what it feels like though its effect is not carried: the
# decrease waits on a passage of time the play has not (ItemSchemas.md §11 q29),
# and the words tell a player what the source's own animation does.
SAID_BY_SPELL = {
    66: "You feel healthier.",     # Cure_Light_Wounds
    69: "You feel much better.",   # Cure_Moderate_Wounds
    139: "You feel whole again.",  # Heal
    330: "You feel woozy.",        # Special_Alcohol_Beer, the one potion here
}                                  #   whose effect is not carried


# What a potion looks like, by the same Subtype, written on the definition as
# its description - the thing itself, where the words above are the use's.
#
# The label says the bottle and never the effect: a player learns what a potion
# does by drinking it, not by reading what it is (ItemSchemas.md §11 q30). The
# words are this tool's own for the reason SAID_BY_SPELL's are - the stock
# potion's real description lives in the base game's data, which a conversion is
# not given - and each is said plainly, so an author can change it on the form
# like any other description. A thing the author described keeps the author's
# words: this is written only where the definition has none.
LOOK_BY_SPELL = {
    66: "A cloudy green draught.",               # Cure_Light_Wounds
    69: "A clear blue draught.",                 # Cure_Moderate_Wounds
    139: "A golden draught, warm to the touch.",  # Heal
    330: "A foaming mug of dark ale.",           # Special_Alcohol_Beer
}


# Where a wearable thing is worn, by the number the source gives its base item
# (NWN's baseitems.2da), in the ten words ItemSchemas.md §5 states for
# aspects.equip.slot.
#
# The number is the only handle there is: a base item's own name lives in NWN's
# data files, which a conversion is not given - the same wall NAMES hits - so
# what is here is what this tool was told, each row checked against the label
# baseitems.2da gives that number. Only the base items this tool has been shown
# are here; one it has not met is reported rather than guessed at (see
# _equip_from_the_source).
#
# NWN has a slot for the arms - a pair of bracers, a pair of gloves - and the
# ten words have none: a `hand` is where a weapon or a shield is held, and
# calling a bracer that would say something the source does not. So those are
# reported, and the armour bonus on them is still written, because the bonus is
# the source's own number whether or not this tool can say where it is worn.
SLOTS_BY_BASE_ITEM = {
    14: "hand",    # baseitems.2da 14, smallshield
    16: "body",    # 16, armor
    17: "head",    # 17, helmet
    19: "neck",    # 19, amulet
    21: "waist",   # 21, belt
    26: "foot",    # 26, boots
    52: "finger",  # 52, ring
    56: "hand",    # 56, largeshield
    57: "hand",    # 57, towershield
    80: "back",    # 80, cloak
}


# What a thing made of a base item weighs, in tenths of a pound, by the same
# number (NWN's baseitems.2da, its `TenthLBS` column): a club is 30, a book 10,
# a potion or a ring 1, a gem 0. The source states no weight on an item at all -
# its fields carry a cost, a stack size and a charge count, and the base item is
# the whole of what it weighs - so this is the only place a weight can come from,
# and it is the source's own number, carried as it stands (economy.weight;
# ItemSchemas.md §4, the unit still open in #122). Only the base items this tool
# has been shown are here, the rule SLOTS_BY_BASE_ITEM states one table up: one
# the tool has not met is reported rather than guessed at (see _catalogue).
TENTHS_BY_BASE_ITEM = {
    19: 5,     # baseitems.2da 19, amulet
    28: 30,    # 28, club
    49: 1,     # 49, potions
    52: 1,     # 52, ring
    65: 1,     # 65, key
    69: 1,     # 69, cslashweapon
    73: 1,     # 73, creatureitem
    74: 10,    # 74, book
    77: 0,     # 77, gem
    78: 10,    # 78, bracer
    79: 5,     # 79, miscthin
}


# Ten percentile points are one point of the twenty-sided roll a fight makes
# (ItemSchemas.md §6): the game's own scale, and not the notation's, which is why
# the two are both written - the source's "+1" beside the 10 the game reads.
POINTS_PER_ROLL_POINT = 10


def _equip_from_the_source(base_item, properties, report, identifier):
    """What the source's property list says about wearing a thing.

    Returns the aspects.equip record to write, or None where the source states no
    armour bonus on the thing. A bonus is written with the place it is worn where
    this tool has a word for that place and without one where it does not, and
    every property number this tool has no reading for is named in the run's
    report rather than dropped.
    """
    bonus = None
    for one in properties or []:
        if one.get("name") == ARMOUR_BONUS_PROPERTY:
            cost = one.get("cost")
            if isinstance(cost, int) and cost > 0:
                bonus = cost
        elif one.get("name") == CAST_SPELL_PROPERTY:
            # A spell is not the thing's wearing; _cast_from_the_source reads
            # it, and names the ones this tool has no reading for.
            continue
        elif one.get("name") is not None:
            report["properties_not_read"].add(
                "%s (property %s)" % (identifier, one["name"]))
    if bonus is None:
        return None
    equip = {}
    slot = SLOTS_BY_BASE_ITEM.get(base_item)
    if slot:
        equip["slot"] = slot
    else:
        report["no_word_for_where_it_is_worn"].add(
            "%s (base item %s)" % (identifier, base_item))
    equip["defense"] = {"raw": "+%d" % bonus,
                        "backend": bonus * POINTS_PER_ROLL_POINT}
    return equip


def _cast_from_the_source(properties, report, identifier):
    """What the source's property list says a use of the thing does and says,
    and what the thing looks like.

    A potion's whole magic is one Cast Spell entry, whose Subtype names the spell
    (HEALING_BY_SPELL's amounts, SAID_BY_SPELL's words, LOOK_BY_SPELL's look).
    Returns {"success": the words, "look": what it looks like, "effect": the
    uses[].effect record or None}, or None where the source states no spell on
    the thing. A spell none of the tables has a reading for is named in the
    run's report rather than guessed at, the rule _equip_from_the_source states
    for its own property.

    The effect is the shape ItemSchemas.md §4 states for one: the capability the
    use moves and how much. Health is the only one the play resolves
    (Game._apply_use), so it is the only one this reads. The words are the use's
    success message - this tool's own, since the source states none (see
    SAID_BY_SPELL) - and are carried even where the effect is not, so a potion
    the play cannot work out still tells a player what it tasted like. The look
    is the thing's description and says nothing about the effect.
    """
    cast = None
    for one in properties or []:
        if one.get("name") != CAST_SPELL_PROPERTY:
            continue
        subtype = one.get("subtype")
        amount = HEALING_BY_SPELL.get(subtype)
        words = SAID_BY_SPELL.get(subtype)
        look = LOOK_BY_SPELL.get(subtype)
        if amount is None and words is None and look is None:
            report["properties_not_read"].add(
                "%s (property %s)" % (identifier, one["name"]))
            continue
        cast = {"success": words, "look": look, "effect": None}
        if amount is not None:
            cast["effect"] = {"stats": ["Health"], "amount": dict(amount)}
    return cast


def read_module_ifo(data):
    """The module's own settings, of which the entry area is what a conversion
    needs: Mod_Entry_Area names the area the player starts in."""
    root = Gff(data).struct(0)
    return {"entry_area": str(root.get("Mod_Entry_Area") or "").strip(),
            "tag": str(root.get("Mod_Tag") or "").strip(),
            "start_year": root.get("Mod_StartYear")}


def _toolset_boxes(obj):
    """The toolset's own verb boxes on a placement, ticked ones only.

    *The Aurora Toolset Manual* v1.06 §8.3.1 has the four things a player can do
    with a placeable: use it (`Useable`, and only while it is not also a
    container), open it (a container's click opens the inventory instead), bash
    it while it is not a plot, or examine its name and its description. These are
    the boxes behind that list, and they are read off the placement rather than
    off a blueprint because the toolset writes them into the object the area
    placed - every object, ticked or not, so an unticked box is a 0 in the file
    and never an absent field, and only a ticked one says anything.
    """
    boxes = {}
    if obj.get("HasInventory"):
        boxes["container"] = True
    if obj.get("Useable"):
        boxes["useable"] = True
    if obj.get("Plot"):
        boxes["plot"] = True
    return boxes


def read_area_contents(data):
    """An area's .git: what is actually placed in it.

    The objects are what an area offers a player - the doors out of it, the
    creatures in it, the placeables to look at - and a door's LinkedTo names the
    waypoint or door it leads to, which is how the areas join up.
    """
    g = Gff(data)
    root = g.struct(0)

    def items(label):
        try:
            return root.items(label)
        except Exception:
            return []

    def pick(struct, keys):
        out = {}
        for key in keys:
            value = struct.get(key)
            if isinstance(value, str) and value.strip():
                out[key] = value.strip()
        return out

    def numbers(struct, keys):
        """The same reading for the fields that are numbers, which pick drops.

        A field the struct does not carry at all reads as "" - a GFF holds only
        what was set - so what is kept here is what the module actually wrote,
        and a creature's unset FactionID is absent rather than a zero standing in
        for one (see _creature_catalogue, which reads an absent faction as the
        table's own default).
        """
        out = {}
        for key in keys:
            value = struct.get(key)
            if isinstance(value, (int, float)) and not isinstance(value, bool):
                out[key] = value
        return out

    def contents(struct):
        """What an object holds, and what each of those holds in turn.

        NWN keeps an inventory on the placed object - ItemList for a container's
        contents or a creature's pack, EquipItemList for what a creature wears -
        and an item can hold items of its own, so the same lists are read again
        inside each one.

        What a thing is, what it was placed from, what it costs and what it is
        made of are read. A placement's cost is the fuller number - the source
        writes one on every placed thing, and where its blueprint carries one too
        they agree - so it is read here and beside the blueprint (read_item), and
        _catalogue carries it as economy.cost off the kinds a player may pick up.
        A placement's other own numbers - its stack size, its charges - are the
        source's dice, and the items subschema's units are undefined, so they are
        counted in the report rather than carried. What it is worth in a fight is
        not one of those: an armour bonus is a fact about the thing rather than a
        number of the source's gold, and it is read here and on the blueprint
        alike (read_properties, _equip_from_the_source).
        """
        out = []
        for label in ("ItemList", "EquipItemList"):
            for item in struct.items(label):
                entry = pick(item, ("Tag", "TemplateResRef", "LocalizedName", "Description"))
                entry["cost"] = _a_number(item, "Cost")
                entry["base_item"] = read_base_item(item)
                entry["properties"] = read_properties(item)
                entry["contents"] = contents(item)
                out.append(entry)
        return out

    def placeable(p):
        # A placeable's Description is read like an item's: it is the author's own
        # word for the thing, and the only word a player can be shown where the
        # module ships no blueprint for it - which is every container here, the
        # loot bags and the fruit tree alike. Where it goes is _catalogue's
        # business, and it is the definition's: a description is a property of
        # the kind, as the item side has always treated it. A placeable can also
        # carry a conversation, in the same field a door and a creature use - the
        # fruit tree in the scrub has one - so it is read here and judged by the
        # same rule as a door's: _object_conversation counts it only where it
        # names a dialogue this module holds, and _starts_its_conversation asks
        # whether anything on the thing speaks it.
        entry = pick(p, ("Tag", "LocName", "TemplateResRef", "Description",
                         "Conversation", "KeyName") + STARTER_EVENTS)
        #Locked is read beside KeyName because the two are one fact: a thing
        #states that it starts locked, and names the key that opens it. They are
        #data rather than bytecode, which is what makes a lock the one thing on a
        #placed object this tool can read straight off it
        #(_the_key_a_lock_asks_for).
        #
        #HP and Hardness are read beside them for the same reason: what a bash
        #takes off the thing is a number the area states, not one this tool could
        #derive, and the play has no other place to keep it (the definition's
        #aspects.breakable, _catalogue). `Plot` - whether the thing may be bashed
        #at all - is not a number and is already read as a box by _toolset_boxes.
        entry.update(numbers(p, ("Locked", "HP", "Hardness")))
        entry["contents"] = contents(p)
        #HasInventory is the source's own word for a container, kept whether or
        #not the module put anything in it: an empty chest is still a chest. The
        #rest of the boxes are read beside it: _toolset_boxes.
        entry.update(_toolset_boxes(p))
        return entry

    return {
        #A creature's conversation is read where it is overridden, and its
        #blueprint is read when it is not: see _conversation_of. Its numbers are
        #read beside it for the same reason: what the author changed in the area
        #is the placement's, and a creature he placed as the palette ships it
        #carries its numbers on the blueprint instead (CREATURE_NUMBERS).
        #Appearance_Type is read for the same reason the blueprint's own fields
        #are: the model is the one thing NWN shows a player and never says, and
        #the placement is where the author chose it - a creature he placed as the
        #palette ships it takes the blueprint's, and one he changed in the area
        #says so here (APPEARANCES, _person).
        "creatures": [pick(c, ("Tag", "FirstName", "Conversation",
                               "TemplateResRef"))
                      | numbers(c, CREATURE_NUMBERS)
                      | numbers(c, ("Appearance_Type",))
                      | _creature_events(c)
                      | {"contents": contents(c)}
                      for c in items("Creature List")],
        # A door is read with its model as well as its link: the model is what
        # says whether it is a door a player sees or one of the toolset's
        # invisible transitions, and the description is the author's own word
        # for it where there is one. A door can also carry a conversation - the
        # one out of Sebastian's camp has one - which is a thing a player does in
        # the area, not a way on, and only where a script on the door starts it:
        # hence the events, read alongside the dialogue.
        "doors": [pick(d, ("Tag", "LinkedTo", "LinkedToModule", "TemplateResRef",
                           "Description", "LocName", "GenericType_New", "Conversation",
                           "KeyName")
                          + STARTER_EVENTS) | {"contents": contents(d)}
                  | numbers(d, ("Locked", "HP", "Hardness"))
                  | _toolset_boxes(d)
                  #Where the door stands, in metres. This is the room's own
                  #geometry, and it is the fallback statement of direction: where
                  #the author's own map squares cannot say where the way leads,
                  #which wall the door is in is all there is
                  #(_the_edge_a_way_out_stands_on).
                  | {"at": _where(d, "X", "Y")}
                  for d in items("Door List")],
        "triggers": [pick(t, ("Tag", "LinkedTo", "LinkedToModule", "TransitionDestin"))
                     | {"at": _where(t, "XPosition", "YPosition")}
                     for t in items("TriggerList")],
        #A waypoint's own place is read for the same reason a door's is: it is
        #where a door in some other area puts the player down, so two areas'
        #ends of one way can be read against each other (build_module).
        "waypoints": [pick(w, ("Tag", "LinkedTo", "LinkedToModule"))
                      | {"at": _where(w, "XPosition", "YPosition")}
                      for w in items("WaypointList")],
        #A placeable carries one the same way - the fruit tree in the scrub has
        #one - and the field, with the events that would start it, sits on the
        #tree.
        "placeables": [placeable(p) for p in items("Placeable List")],
        #Sounds placed in the area: ambient and positional ones, named by the
        #toolset for what makes them (WaterPoolSmall) rather than by their sound.
        "sounds": [pick(s, ("Tag", "TemplateResRef")) for s in items("SoundList")],
    }


# ---------------------------------------------------------------- building

# ---------------------------------------------------------------- wording
#
# An area in the original is a picture, not a paragraph. The ARE file keeps a
# name and nothing else: its Comments field is empty in twenty of this
# module's twenty-one areas. What the file does keep is what was put into the
# area - its placeables - and the tileset it was built from, and those two say
# enough for a player to know where they are standing.
#
# The tileset names are the ones the Aurora toolset lists. They are checked
# against nwn.wiki's tileset table rather than guessed, because a wrong one
# would put a desert under the player's feet.
TILESET_SETTING = {
    "ttf01": "the forest",
    "ttd01": "the desert",
    "ttz01": "tropical ground",
    "tno01": "the castle grounds",
    "tic01": "the castle",
    "tin01": "the city",
}

# A placeable template's resref read as what a player would call the thing.
# The first marker found in a resref wins, so a pointed word is listed before
# the general word inside it (a dead tree before trees, a broken chair before
# chairs). The tier decides what a description leads with: 0 is what the area
# is made of, 1 is the fittings standing in it, which matter less.
SCENERY = (
    ("deadtree", "a dead tree", 0),
    ("dragonskull", "a dragon's skull", 0),
    ("stump", "a stump", 0),
    ("palm", "palms", 0),
    ("kelp", "kelp", 0),
    ("moss", "moss", 0),
    ("fern", "ferns", 0),
    ("bush", "bushes", 0),
    ("tree", "trees", 0),
    ("mshroom", "mushrooms", 0),
    ("mushroom", "mushrooms", 0),
    ("mushrm", "mushrooms", 0),
    ("fungus", "fungus", 0),
    ("cacti", "cacti", 0),
    ("cactus", "cacti", 0),
    ("butterfl", "butterflies", 0),
    ("tracks", "tracks", 0),
    ("driftwd", "driftwood", 0),
    ("pebble", "pebbles", 0),
    ("stone", "stones", 0),
    ("boulder", "boulders", 0),
    ("rock", "rocks", 0),
    ("rubble", "rubble", 0),
    ("broken", "broken furniture", 0),
    ("hole", "a hole in the floor", 0),
    ("lootbag", "loot", 0),
    ("tres_", "treasure", 0),
    ("chest", "a chest", 0),
    ("ropecoil", "coiled rope", 0),
    ("campfr", "a campfire", 0),
    ("fencerural", "a rail fence", 0),
    ("hayb", "hay", 0),
    ("smokemag", "smoke", 0),
    ("mist", "mist", 0),
    ("gong", "a gong", 0),
    ("easel", "an easel", 0),
    ("bubbles", "bubbles", 1),
    ("mirror", "mirrors", 1),
    ("chandelier", "candles", 1),
    ("candelabra", "candles", 1),
    ("torch", "torches", 1),
    ("keg", "casks", 1),
    ("barrel", "a barrel", 1),
    ("jar", "jars", 1),
    ("urn", "urns", 1),
    ("vase", "vases", 1),
    ("flower", "flowers", 1),
    ("pottedplant", "a potted plant", 1),
    ("rug", "rugs", 1),
    ("chair", "chairs", 1),
    ("bench", "benches", 1),
    ("stool", "a stool", 1),
    ("couch", "a couch", 1),
    ("table", "a table", 1),
    ("book", "books", 1),
)


def _setting_clause(area):
    """Where an area is, when it is, and what its sky is doing.

    The original records these and never says them: an area is night or day,
    and carries a percentage chance of rain, snow and lightning plus a wind
    strength. Read as a place - "the forest at night, in rain" - they are most
    of what a text game has instead of a picture.
    """
    clause = TILESET_SETTING.get(str(area.get("tileset", "")).lower(), "")
    if area.get("is_night"):
        clause += " at night"
    weather = []
    for key, word in (("chance_rain", "rain"), ("chance_snow", "snow"),
                      ("chance_lightning", "lightning")):
        chance = int(area.get(key) or 0)
        if chance >= 100:
            weather.append(word)
        elif chance > 0:
            weather.append("occasional %s" % word)
    if area.get("wind_power"):
        weather.append("wind")
    if weather:
        clause += ", in %s" % _and_list(weather)
    return clause


def _scenery_of(placeables, limit=4):
    """What the props in an area read as, most telling first.

    Counted by the phrase they map to, then ranked by tier and how many there
    are, so an area's own ground beats the furniture standing on it and the
    commonest of each kind is named first. Only the first few are kept: a
    description is a sentence, not an inventory.
    """
    groups, order = {}, []
    for placeable in placeables:
        resref = str(placeable.get("TemplateResRef") or "").lower()
        for marker, phrase, tier in SCENERY:
            if marker in resref:
                if phrase not in groups:
                    groups[phrase] = [0, tier, len(order)]
                    order.append(phrase)
                groups[phrase][0] += 1
                break
    ranked = sorted(groups, key=lambda phrase: (groups[phrase][1], -groups[phrase][0],
                                                groups[phrase][2]))
    return ranked[:limit]


def _sentence(words):
    """A list of things as one sentence: "a b and c." with the first word capped."""
    listed = _and_list(words)
    return "%s." % (listed[0].upper() + listed[1:]) if listed else ""


def _starting_index(dialogue):
    """Which of a conversation's entries it opens on.

    The original marks one or more entries as starting points; the first is the
    one a listener hears, and the one both the option into a conversation and
    the option's label are read from, so they cannot come to disagree.
    """
    entries, starting = dialogue.get("entries") or [], dialogue.get("starting") or []
    if starting and isinstance(starting[0], int) and 0 <= starting[0] < len(entries):
        return starting[0]
    return 0


def _opening_line(dialogue, limit=64):
    """The first thing a conversation says, short enough to be a menu option.

    A player picking a conversation off a list should see what it opens with
    rather than the resref it was written under, and the original's own lines
    run long, so one is cut at a word and trailed off.
    """
    entries = dialogue.get("entries") or []
    if not entries:
        return ""
    line = " ".join(str(entries[_starting_index(dialogue)].get("text", "")).split())
    if len(line) <= limit:
        return line
    cut = line[:limit]
    return (cut[:cut.rfind(" ")].rstrip(" ,;:.") if cut.rfind(" ") > 0 else cut) + "..."


# The author named the areas as map squares - a letter and a row - and gave some
# of them compass words in the same breath: d9SebastianWest is a square he called
# west of E9, e10SebastianSouth one he called south of it, g5BoatNorth north of
# G9. So a direction can be told from two names where the module states none.
#
# Read as his words read them - letters west to east, rows counting southward -
# all three of those names are true, and so is every name the recreation gave a
# place. The recreation follows his words, which is all a direction here can be:
# what a player is being told is where the next place lies.
#
# His rooms say something else, and by his rooms the grid comes out transposed.
# The only bearings NWN itself holds are inside a room - the wall a doorway or a
# step stands against, and the edge of the next area the object it links to
# stands against, an area being a box of its own with no place on any map - and
# of the 39 ways between two areas that both stand on his map and whose end in
# the room left behind stands against an edge, 29 fit that transposed reading
# and 5 fit the one his words describe; on the 27 of them whose two ends agree
# with each other it is 25 to none. His written map and his rooms contradict
# each other by a quarter turn, and a doorway in a room's north wall cannot say
# where the place behind it is.
#
# So the way out's own edge is the fallback, answering only where the map cannot
# - a room off it at either end, or two areas standing on one square - and the
# run names every way out where the wall and the squares disagree.
#
# The letter range is the island's own: nothing here is named past I.
MAP_SQUARE = re.compile(r"(?i)(?:^|_|p1)([a-i])(\d{1,2})")

# Which way out of its own area a way out is on, against the area's own edges.
OPPOSITE_EDGE = {"north": "south", "south": "north", "east": "west", "west": "east"}

# How near an edge a way out has to stand to be read as being on it: one tile.
# A way out of a room is a doorway or a step, and both sit against a wall: of
# this module's 43 ways out - the source's own doors and triggers, counted once
# for each pair of areas - 39 stand within ten metres of an edge of the room
# left behind, and
# the four that do not are the castle grounds' door into the Great Hall and
# three paths the author left out in the open - the ship's, the kelp shore's and
# Stephano's camp's, all three of them onto the beach. The map page counts the
# same doors and triggers one by one rather than one per pair of areas, and gets
# 43 of 47. Arrival is the same reading from the other end: 39 of the 47 places
# a player lands stand against an edge, the beach taking five of the eight ways
# into it on open ground. It is not where a direction is read from: which wall
# of its room a doorway is in says nothing about where the place behind it is
# (_compass).
EDGE_MARGIN = TILE_METRES


def _map_square(*names):
    """Which square of the original's map an area stands on, as (letter, row).

    The resref carries it most cleanly (p1_f6caliban), then the author's handle
    (d10Sebastian), then the area's own Name (E9). Anything with no square
    comes back as (None, None) - the castle is inside and outside, not on the
    map at all - and an exit to or from such an area is offered without a
    direction rather than with a made-up one.
    """
    for name in names:
        found = MAP_SQUARE.search(str(name))
        if found:
            return found.group(1).upper(), int(found.group(2))
    return None, None


def _compass(here, there):
    """Which way one square lies from another: "north", "south-east", "".

    The letter is the east-west axis and the row is the north-south one: the
    reading the author's own words describe, in which E9 lies east of D9 (its
    letter is one higher) and E10 lies south of E9 (its row is one higher), so
    that d9SebastianWest, e10SebastianSouth and g5BoatNorth all come out true.
    See MAP_SQUARE above: his rooms lie the other way round, and it is his words
    this follows.

    Empty when either area is off the map, and empty when the two are the same
    square, which the author did use: two entrances to one place, one square
    apart in name only.
    """
    if not here[0] or not there[0]:
        return ""
    east_west = "east" if there[0] > here[0] else "west" if there[0] < here[0] else ""
    north_south = "south" if there[1] > here[1] else "north" if there[1] < here[1] else ""
    return "-".join(part for part in (north_south, east_west) if part)


def _the_edge_a_way_out_stands_on(at, area):
    """Which edge of its own area a way out stands on, or "" for none.

    The statement of direction a room makes about itself, and the fallback one:
    the author's own map squares say where a place is (_compass), while this says
    only which wall of the room a doorway or a step is in, which is the room's
    own geometry and not the island's. It answers where no square does - an area
    off the map at either end, or two areas standing on one square - and a
    way out standing out in the middle of its area stands on no edge, so the way
    is offered with no direction rather than with a made-up one.
    """
    if not at or not area:
        return ""
    width, height = area.get("width") or 0.0, area.get("height") or 0.0
    if not width or not height:
        return ""
    x, y = at
    from_the_edge = {"west": x, "east": width - x, "south": y, "north": height - y}
    side = min(from_the_edge, key=lambda edge: from_the_edge[edge])
    return side if from_the_edge[side] <= EDGE_MARGIN else ""


def _says_direction(name, way):
    """Whether a place's own name already gives the direction to it.

    A name written by hand may carry the compass itself - "The southern woods",
    "The western woods", "The north shore" - and an option saying "Go south to
    the southern woods" says it twice over. The direction is dropped when any
    word of the name begins with a word of it, as "southern" begins with "south".

    Those names are the author's own words for his squares, and the squares are
    the island's own layout (MAP_SQUARE), so a name's compass word is the
    direction a step takes exactly when the two places really do lie that way: a
    step to the southern woods from the west still reads west, and only a step
    that runs south has its direction dropped as already said.
    """
    words = [word.lower() for word in str(name).split()]
    return any(word.startswith(part) for part in way.split("-") for word in words)


# The words that make a way through a doorway in the module's own prose.
DOOR_WORDS = ("door", "gate", "hatch", "portcullis", "doorway")


def _says_doorway(dialogues, contents, resref):
    """Whether the words the author wrote for an area name a way through it.

    Which of an area's door objects is a door a player sees cannot be read from
    the module, and not from the object either. A door carries two appearance
    fields, and the tables they index are the install's rather than the
    module's: `Appearance` indexes doortypes.2da and `GenericType_New` indexes
    genericdoors.2da. Read from the install they still do not settle it, because
    the toolset uses the same objects for invisible transitions between areas -
    the woods' `E9EXIT` is appearance 54, `FrstTranPly*TF`, VisibleModel 0, which
    draws nothing at all, while `E9ENTER` beside it is appearance 8, `wallyDoor`,
    which draws a forest door. The prose does say -
    Stephano tells a player to take "that door behind you", and nothing said
    in the scrub mentions a doorway at all - so the words are what is read.
    Every line of every conversation placed in the area counts, because a
    person telling a player about a door is talking about the room they are
    both standing in.
    """
    lines = []
    for creature in contents.get(resref, {}).get("creatures", []):
        dialogue = dialogues.get(_conversation_of(creature, dialogues))
        if not dialogue:
            continue
        for kind in ("entries", "replies"):
            lines += [str(item.get("text", "")) for item in dialogue[kind]]
    written = " ".join(lines).lower()
    return any(word in written for word in DOOR_WORDS)


def _inline(name):
    """A place's name as it reads inside a sentence.

    A hand-written name may begin with an article - The ship, The beach, The
    woods - and a capital in the middle of a line ("You are in The ship") reads
    as a mistake. The name keeps its capital as a name, on the location and in
    the places the game reads it, and loses it where a sentence carries it.
    """
    if str(name).split(" ", 1)[0] in ("The", "A", "An"):
        return name[0].lower() + name[1:]
    return name


# What a placed sound reads as, to a player who cannot hear it. The toolset
# names a sound for what makes it and how long it lasts - WaterPoolSmall,
# SteamLongBursts - so the word naming the substance is taken out of the name
# where one is known, and a name with nothing known in it is read out as words
# rather than dropped, so an author's own vocabulary is not lost in silence.
SOUND_WORDS = (
    ("water", "water"), ("pool", "water"), ("fountain", "a fountain"),
    ("steam", "steam"), ("hiss", "hissing"), ("bubbl", "bubbling"),
    ("wind", "wind"), ("gust", "the wind"), ("thunder", "thunder"),
    ("rain", "rain"), ("fire", "fire"), ("crackl", "a crackling fire"),
    ("bird", "birds"), ("gull", "gulls"), ("crowd", "a crowd"),
    ("voice", "voices"), ("chant", "chanting"), ("bell", "a bell"),
    ("battle", "fighting"), ("clash", "clashing"), ("wave", "waves"),
    ("sea", "the sea"), ("surf", "surf"), ("river", "a river"),
    ("market", "a market"), ("forge", "a forge"), ("anvil", "an anvil"),
    ("hammer", "hammering"), ("crow", "crows"), ("wolf", "wolves"),
)


def _words_of(name):
    """A toolset name read out as words: WaterPoolSmall -> "water pool small"."""
    words, current = [], ""
    for character in str(name):
        if character.isupper() and current:
            words.append(current)
            current = character
        elif character.isdigit():
            continue
        else:
            current += character
    if current:
        words.append(current)
    spelled = []
    for word in words:
        word = word.strip("_ ")
        if word and word.lower() not in [w.lower() for w in spelled]:
            spelled.append(word)
    return " ".join(spelled).lower()


def _heard(sounds, limit=3):
    """What the sounds placed in an area read as, in the order they are placed."""
    phrases, order = [], []
    for sound in sounds:
        name = str(sound.get("Tag") or sound.get("TemplateResRef") or "").strip()
        if not name:
            continue
        low = name.lower()
        phrase = ""
        for marker, words in SOUND_WORDS:
            if marker in low:
                phrase = words
                break
        if not phrase:
            #Nothing known in the name: the words are what the module says, and
            #the run reports them, so a vocabulary this file has not met is
            #visible rather than invented.
            phrase = _words_of(name)
        if phrase and phrase not in phrases:
            phrases.append(phrase)
            order.append(name)
    return phrases[:limit]


def _and_list(words):
    """Words joined the way a person lists them: "a", "a and b", "a, b and c"."""
    words = [w for w in words if w]
    if len(words) < 2:
        return words[0] if words else ""
    return "%s and %s" % (", ".join(words[:-1]), words[-1])


def read_sidecar(path, section, described):
    """Hand-written words from a file kept beside this tool, if there is one.

    One reader for both tables, because they are the same kind of thing: words
    an author wrote by hand, in the module's voice, that the converter prefers
    over what it can work out for itself. The shape is {"<section>": {"<id>":
    {"<field>": "<words>"}}}, where the id is the area's resref for `areas` and
    the definition's id for `items`. A key beginning with an underscore is a
    note to the reader and not an entry, and a field left empty counts as left
    out, so a file can show its shape without saying anything. A missing file is
    not an error: the converter composes what it can from the module instead.
    """
    if not path or not os.path.isfile(path):
        return {}
    with open(path) as f:
        data = json.load(f)
    if not isinstance(data, dict) or not isinstance(data.get(section), dict):
        raise ValueError("%s: no '%s' object" % (path, section))
    written = {}
    for identifier, entry in data[section].items():
        if str(identifier).startswith("_"):
            continue
        if not isinstance(entry, dict):
            raise ValueError("%s: '%s' is not an object of words about %s"
                             % (path, identifier, described))
        fields = {str(k): str(v).strip() for k, v in entry.items() if v}
        if fields:
            written[str(identifier)] = fields
    return written


# The name the Aurora toolset gives an area before anyone renames it. An area
# still carrying one was never named by its author, so its Name is used instead.
PLACEHOLDER_TAG = re.compile(r"^area\d*$", re.I)


def _authored_name(areas, resref):
    """What to call an area: its author's handle, or its Name if it has none.

    A handle that is empty, carries the toolset's placeholder, or is shared
    with another area names nothing, so the area's own Name is preferred then.
    """
    tags = Counter(str(a["tag"]).strip() for a in areas.values())
    area = areas[resref]
    tag = str(area["tag"]).strip()
    if tag and tags[tag] == 1 and not PLACEHOLDER_TAG.match(tag):
        return tag
    return (str(area["name"]).strip() or str(area["resref"]).strip() or resref)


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


# A definition's id, and the reference a placement makes to one, are keys in the
# module document, written in the alphabet the item schema states for a key:
# lower-case letters, digits and underscores. What they are read from is the
# author's own tag, so a tag is folded rather than rewritten.
def _safe_id(text):
    return re.sub(r"[^a-z0-9_]+", "_", str(text or "").strip().lower()).strip("_")


def _authored(text, tag):
    """A display name a toolset field gives a thing, or "" where the field is
    only the thing's own tag read back.

    The toolset repeats the tag when nobody typed a name - the same placeholder
    _authored_name refuses for an area - and a tag is a handle, not a name to put
    in front of a player.
    """
    text, tag = str(text or "").strip(), str(tag or "").strip()
    return "" if not text or text.lower() == tag.lower() else text


def _deep(thing):
    """A placed thing and everything it holds, nesting included."""
    yield thing
    for nested in thing.get("contents", []):
        for deeper in _deep(nested):
            yield deeper


def _placements_in(area_contents):
    """Every thing an area's .git places, whoever holds it, in the order read.

    A holder is not itself one of its placements: an area holds a chest, and the
    chest's contents are placements inside it, so the holder is walked but never
    yielded.
    """
    for kind in ("creatures", "placeables", "doors"):
        for holder in area_contents.get(kind, []):
            for thing in holder.get("contents", []):
                for placement in _deep(thing):
                    yield placement


def _places_of(contents, resref):
    """How many places a blueprint stands in, and how many areas hold one.

    Holders and holdings alike, since a definition's words are read by whatever
    a space holds and a chest is as much a placement as what is inside it.
    """
    places, areas = 0, 0
    for area in sorted(contents):
        here = 0
        for kind in ("placeables", "doors"):
            for holder in contents[area].get(kind, []):
                for thing in _deep(holder):
                    if str(thing.get("TemplateResRef") or "").strip().lower() == resref:
                        here += 1
        if here:
            areas += 1
            places += here
    return places, areas


def _held_in_a_space(thing):
    """Whether a space's records state this thing, or the area's prose is the
    whole of it.

    A thing is held when it holds something - a chest's contents are placements
    inside it, and a placement names a definition, so a thing with contents has
    to be one - and when the author made something of it, because a room offers a
    thing by what it can answer with and a room cannot offer what it has no
    record of (ScriptsAndState.md §5). The author makes something of a thing by
    writing words about it - a description is what a room offers to look at - or
    by ticking a box that gives it a verb: `Useable` is the toolset's own lever
    for a placeable being interactive at all, and the tracks the original lets a
    player follow are the one thing in this module it is ticked on and nothing
    else is. Everything else an area places is scenery: a tree nobody wrote about
    and nobody can use, a fence, a campfire stands in the area's own prose and
    nowhere else, which is most of what an area places.

    ModuleSchemas.md §4 states the same thing from the other side: a provision
    is the initial placement of instances of a definition, and the registry's
    own row for a placed object in an area is one.

    A door that holds something is held on the same rule, and the run says so:
    the catalogue defines a placeable that holds something by its tag, and a
    door has no tag of its own to be defined by - every door of a stock kind
    wears the one resref - so nothing here keeps a door's own inventory. A door
    is a way on - the room offers the way through it as an option of the room's
    own - and the verb the toolset gives it is carried beside that, doing nothing
    yet (#125, #126).
    """
    return bool(thing.get("container") or thing.get("contents") or thing.get("useable")
                or str(thing.get("Description") or "").strip())


def _verbs_the_source_offers(thing, kind):
    """The verbs the original offered on a placed thing, as its own boxes say.

    The same manual page _toolset_boxes reads: a player can use a placeable with
    `Useable` ticked and not also a container, open it when it is a container,
    bash it while it is not a plot, or examine it. A door opens - that is what a
    door is - and is bashed on the same rule as anything else. Looking at a thing
    is not listed: a description is the thing's own words and the game offers the
    verb for it itself (ScriptsAndState.md §5), so what is here is a thing's
    verbs *besides* being looked at.

    Nothing resolves any of them. A verb is carried because it is what the
    original offered, so that a player can be shown the whole of what a thing can
    be asked and so that the game has something to answer for (#128).
    """
    holds = bool(thing.get("container") or thing.get("contents"))
    verbs = []
    if kind == "doors":
        verbs.append("open")
    elif thing.get("useable") and not holds:
        verbs.append("use")
    if holds and "open" not in verbs:
        verbs.append("open")
    if not thing.get("plot"):
        verbs.append("bash")
    return verbs


def _the_key_a_lock_asks_for(names, by_tag, identifier, report):
    """The definition a placed thing's lock names as its key, or "".

    `names` is the `KeyName` of every placement of the thing that is locked,
    which is the *tag* of the key object rather than its resref, so `by_tag`
    resolves it to the definition the key's blueprint is. A lock naming a key the
    module does not ship has no definition to ask for, and the run says so
    (report["locks_without_a_key"]) rather than writing a condition on a thing
    that is nowhere in the document.

    Two placements of one thing locked with two different keys is no one answer
    to put in a definition, which describes a kind - the same rule the verbs
    above follow - so it is left unlocked and reported
    (report["locks_two_ways"]).
    """
    if not names:
        return ""
    if len(names) > 1:
        report["locks_two_ways"].add(identifier)
        return ""
    tag = next(iter(names))
    key = by_tag.get(tag, "")
    if not key:
        report["locks_without_a_key"].add("%s (locked with %s)" % (identifier, tag))
        return ""
    report["locks_from_the_source"].add("%s opens with %s" % (identifier, key))
    return key


def _use_from_the_kind(resref):
    """The use a thing is given because of the kind of thing it is - a copy of
    VERBS_BY_KIND's entry for the resref's kind, or None where no kind claims it.

    A copy, so that a definition the catalogue appends it to owns its own
    record: the table is read once per run and a document must not be able to
    write back into it.
    """
    for prefix in sorted(VERBS_BY_KIND):
        if str(resref or "").startswith(prefix):
            return dict(VERBS_BY_KIND[prefix])
    return None


def _thing_id(thing, by_resref):
    """The definition a placed thing was placed from: (id, and whether the module
    holds that definition).

    A thing is defined by the module's blueprint for it where the module ships
    one. Where it does not, the thing placed is the only word there is, and only
    a container is defined that way: a chest the module ships no blueprint for is
    still a holder, because what it holds is written as placements inside it. Any
    other thing the module does not ship a blueprint for is named by the source's
    own resref, which the catalogue then defines as this module's own copy of it
    - the module is self-contained and may not reference a definition it does not
    hold, so a stock NWN gem is defined here too, with the name the source gave
    it if it gave one.

    Held=False therefore means "not yet defined", not "not this module's to
    define": the catalogue runs after the placements and closes every one of
    them. A false that survives the whole run is a thing the catalogue had no
    identifier for, which the run counts and prints rather than dropping.
    """
    resref = str(thing.get("TemplateResRef") or "").strip().lower()
    if resref in by_resref:
        return by_resref[resref], True
    if thing.get("container"):
        return _safe_id(thing.get("Tag")), True
    return _safe_id(resref or thing.get("Tag")), False


def _placement(thing, by_resref, report, carried=False):
    """A placed thing as a provision: the definition it names, and what it holds.

    The shape is the one ModuleSchemas.md §4 states for a provision, and it is
    the same wherever a thing is held: a chest placed in a space, and a thing
    inside that chest, differ by nesting rather than by shape.

    `carried` is whether the thing was held inside something - a chest's
    contents, or what a person carries - as against placed in a space itself,
    and it is written as `takeable`: the line the source draws between an item
    and a placeable is exactly this one (`_held_in_a_space` is about what a room
    offers to look at, which a tree the author wrote about is, and that tree is
    no more a player's to pick up than the chest beside it). Only a true is
    written, so a module that states nothing says the thing stands where it is -
    a document hand-written from ModuleSchemas.md puts `takeable` on what a
    player may walk off with and nothing else.
    """
    identifier, held = _thing_id(thing, by_resref)
    if not held:
        report["placements_without_a_definition"] += 1
        report["undefined_blueprints"].add(identifier)
    placement = {"id": identifier}
    if carried:
        placement["takeable"] = True
        report["takeable"] += 1
    inside = [_placement(nested, by_resref, report, True)
              for nested in thing.get("contents", [])]
    if inside:
        placement["contents"] = inside
    return placement


def _placements_written(placements):
    """How many placements a written provision holds, nesting included."""
    return len(placements) + sum(_placements_written(p.get("contents", [])) for p in placements)


def _container_slots(definitions, locations, report):
    """Give each container the most things any one placement of it holds.

    NWN says only that a placeable is a container (HasInventory) and never how
    much one holds: the only word on that is what the author put inside it. The
    items schema has the field for it (container.slots, ItemSchemas.md), and the
    toolset fills it in when it reads and writes a document - the most things any
    one placement of the thing holds, or 1 where nothing is placed in it. This
    tool writes the whole document, so a run that left the field empty would drop
    what the toolset had filled in; it is written here, by the same rule, and the
    run says what it wrote.

    Counted through the provisions this run wrote rather than the source's own
    contents, so the count is of what the document holds: a thing inside a chest is
    counted for the chest, and a container inside one is counted on its own - the
    nesting _catalogue gives such a container its own definition for, and
    _placement writes into a placement's contents.
    """
    holds = {}

    def count(placements):
        for placement in placements:
            inside = placement.get("contents")
            inside = inside if isinstance(inside, list) else []
            tag = str(placement.get("id", ""))
            if tag and int(holds.get(tag, 0)) < len(inside):
                holds[tag] = len(inside)
            count(inside)

    for location in locations:
        for space in location.get("spaces", []):
            count(space.get("provisions") or [])
            for person in space.get("occupants") or []:
                count(person.get("provisions") or [])

    written = {}
    for record in definitions:
        aspects = record.get("aspects")
        if not isinstance(aspects, dict):
            continue
        container = aspects.get("container")
        if not isinstance(container, dict) or "slots" in container:
            continue      # a count that is there is the document's, as the toolset keeps it
        identifier = str(record.get("id", ""))
        container["slots"] = max(1, int(holds.get(identifier, 0)))
        written[identifier] = container["slots"]
    report["container_slots"] = written


# What a creature looks like, where this tool has to say it for the source.
#
# The source keeps it in one number - `Appearance_Type`, a row of appearance.2da
# - and the model that row names is the whole of what a player sees of a
# creature. The original shows it and never says it, the way it shows a doorway
# or a chest, so a document that carries a creature as a name and a conversation
# says nothing about the one thing the source states and the recreation cannot
# draw. This table is where that is answered: the row the source names, and the
# words for what it is.
#
# Keyed by the source's own numbering, the way NAMES is keyed by a resref, and
# written onto the occupant as `appearance` (ModuleSchemas.md §4). The words are
# this tool's and not the source's: the source's own words for a row are a StrRef
# into NWN's dialog.tlk, which a conversion is not given, and the model itself is
# not in the module either.
#
# A row belongs here when the room's own name for the creature does not already
# say it. The converted module's Katana is the case: she stands in the great hall
# placed from `nw_comfemale`, the stock commoner, and the author's placement sets
# her appearance to 202 - Cat_Panther, where the blueprint it was placed from
# says a human woman - so the room says "Katana, a black panther", and the one
# thing the author typed over the blueprint that a player would have seen is said
# rather than lost. The dog in the scrub and the seagull in the mushroom grove
# are 176 and 292, and are left out on purpose: each is already named for what it
# is, and a room line reading "Dog, a dog" would be this tool talking to hear
# itself. Nothing is reported for a row that is not here, for the same reason
# nwn_area_text.json reports nothing about an area it does not describe: a table
# of what the tool has to say is not a reading of the source that could fail.
APPEARANCES = {
    202: "a black panther",     # appearance.2da 202, Cat_Panther
}


def _person(creature, name, conversation, by_resref, creature_by_resref, report):
    """Someone standing in a space, as the module document records them.

    The id is the tag the module placed them under, kept as the module writes it,
    because that is what the original's own scripts look a person up by -
    GetObjectByTag("TRINCULO"), GetObjectByTag("SAILOR") - and because two
    placements can differ by nothing else: this module places a Trinculo on the
    ship and a TRINCULO on the kelp shore. Only a definition's id is folded to
    the item schema's alphabet.

    `creature` names the definition they were placed from, and the module holds
    every one of them: fourteen of these people are placed from stock NWN
    blueprints, which _creature_catalogue copies into the section under the
    source's own resref, exactly as _catalogue does for the stock items. A
    module is self-contained, so an occupant may not name a definition its own
    file does not hold.

    The name and the conversation are the placement's own words - what the author
    typed over the blueprint in the area - and only where the placement says them.
    A person put here by their blueprint instead has none of their own: the
    definition carries the blueprint's name and dialogue, and the occupant is a
    reference and nothing more. What they carry is held the way a container holds
    things: a placement inside a placement, on the person rather than on the space.

    A person the author's own OnSpawn makes invisible is written as one who is not
    named among the people of the room they stand in (`hidden`), which is the
    whole of what the invisibility comes to in a document: see CREATURE_SCRIPTS.

    What they look like is written the same way, as `appearance`, where this tool
    has words for the model the placement names. Read off the placement and not
    off the blueprint, because the appearance is the author's own where it is
    stated at all: NWN's engine draws whatever the area chose, and a document
    that draws nothing has only the source's number to go on (APPEARANCES).
    """
    person = {"id": str(creature.get("Tag") or "").strip()}
    resref = str(creature.get("TemplateResRef") or "").strip().lower()
    if resref:
        identifier = creature_by_resref.get(resref) or _safe_id(resref)
        person["creature"] = identifier
        if resref not in creature_by_resref:
            report["placements_without_a_creature_definition"] += 1
            report["undefined_creatures"].add(identifier)
    if name:
        person["name"] = name
    if conversation:
        person["conversation"] = conversation
    # What the author said through the creature's own events, where the table has
    # a reading for it (CREATURE_SCRIPTS). Only `unseen` is written here: a line
    # a person says is an action of the space they stand in and not a fact about
    # them, so it is written by the area loop that builds the space's arrivals.
    if _script_on_a_creature(creature.get("ScriptSpawn")).get("unseen"):
        person["hidden"] = True
    # And what the source says this one looks like, where this tool has words for
    # it (APPEARANCES). A creature with no tag has no id to be reported under and
    # is not written as an occupant at all, so the words are not written either.
    told = APPEARANCES.get(_a_number(creature, "Appearance_Type"))
    if told and person["id"]:
        person["appearance"] = told
        report["appearances_told"][person["id"]] = told
    held = [_placement(thing, by_resref, report, True) for thing in creature.get("contents", [])]
    if held:
        person["provisions"] = held
    return person


# What to call a definition the source cannot name.
#
# A definition ends up unnamed when the words for it are not in the module: a
# stock blueprint's name is a StrRef into NWN's dialog.tlk, which a conversion is
# not given, and a placeable can be placed with no name at all. The run reports
# those (see _catalogue) instead of the converter coining names it cannot read
# out of a palette that is not on this machine. This table is the author's answer
# to that report, and it lives here rather than in the module so that a re-run of
# the conversion writes the same document: a hand-named module would lose its
# names the next time its .mod was converted.
#
# Keyed by the definition's id - a placed thing by its tag, a blueprint by its
# resref - and written into a definition that has no name of its own, so a name
# the source does carry is never overruled. A name here is a display name; only
# what the source's own handle says is claimed for it, and a thing nobody can
# read is left out rather than guessed at, so the run still reports it.
NAMES = {
    # The things the module places, named by the tag it places them under.
    "x3_plc_barrel1": "a barrel",
    "x3_plc_jars001": "some jars",
    "x0_tres_goldlow": "a heap of gold",
    "bathchest": "a chest",
    "dinnerchest": "a chest",
    "jailchest": "a chest",
    "p1h5lootbag": "a loot bag",
    # Scenery the author made something of, named the same way. The source ships
    # no blueprint for these, so each takes the definition its resref names, and
    # the toolset typed no name on any of them (LocName "Exit" is the tag EXIT
    # read back, the tree and the tracks have none at all). The tracks are the
    # one thing here he gave a verb to and no words: `Useable` ticked on every
    # placement of them, and `Plot` with it, so they are used and not bashed.
    # What use of them says is WORDS', further down.
    "nw_door_stone": "a stone door",
    # What the stock appearance behind the resref is: appearances 547 and 546 are
    # "Tree, Orange, Medium" and "Tree, Orange, Large" in placeables.2da, so the
    # trees ccady saw standing in Caliban's ground and in the scrub are both
    # orange trees - the fruit Caliban asks about and names in his own script
    # (calibanfruitpath), and the tree whose conversation is read as words about
    # it (SPOKEN_AS_WORDS). A tree of either resref becomes a definition only
    # where the author wrote about that placement, so each name is read in the
    # one room whose tree the author made something of.
    "x3_plc_treem017": "an orange tree",
    "x3_plc_treel017": "an orange tree",
    "tracks": "tracks",
    # Blueprints the module ships, named by the resref's own word.
    "castlekey": "a castle key",
    # The one shipped thing the module wears rather than places: it_crewps025 is
    # what the crab blueprint equips, in the slot a creature's own attack goes.
    "nw_it_crewps031": "a creature's weapon",
    # NWN's stock palette, named by what the resref says the thing is and no
    # more: which potion, and which gem, is in NWN's data files.
    "nw_it_creitem005": "a creature's kit",
    "nw_it_creitem201": "a creature's kit",
    "nw_it_gem005": "a gem",
    "nw_it_gem006": "a gem",
    "nw_it_gem009": "a gem",
    "nw_it_gem010": "a gem",
    "nw_it_gem012": "a gem",
    "nw_it_mbracer007": "a pair of bracers",
    "nw_it_mneck001": "a necklace",
    "nw_it_mpotion001": "a potion",
    "nw_it_mpotion012": "a potion",
    "nw_it_mpotion020": "a potion",
    "nw_it_mpotion021": "a potion",
    "nw_it_mring001": "a ring",
    # NWN's stock creatures, named the same way and read just as rarely: what a
    # person is *called* is the placement's word, and the author typed Trinculo,
    # King, Sailor and Dog over these eleven appearances, so a name here is only
    # ever reached by someone an area never named - the seagull in the mushroom
    # grove. The two nw_gyp* resrefs are the appearances the source's own word
    # for is a slur, so they are named the neutral word for the same kind of
    # stock figure rather than nothing: a definition is what a person *is*, and
    # the people wearing these appearances are already named by the areas they
    # stand in (Trinculo on the ship and the kelp shore, Ariel in the woods).
    "nw_beggmale": "a beggar",
    "nw_comfemale": "a commoner",
    "nw_commale": "a commoner",
    "nw_dog": "a dog",
    "nw_guard": "a guard",
    "nw_gypmale": "a traveller",
    "nw_gypsy007": "a traveller",
    "nw_humsailor": "a sailor",
    "nw_noblmale": "a nobleman",
    "nw_seagullwalk": "a seagull",
    "nw_shopkeep": "a shopkeeper",
}


# The words the author meant a use to say, where this tool has to say them for
# him - keyed as NAMES is, by the definition's id, and then by the verb.
#
# A use's words are a script's: the toolset fires `OnUsed`, and the script says
# what came of it. A script is bytecode, which a document cannot read, and the
# module does not always ship it either - the tracks' `x1_tracks_used` is a
# stock `x1_` script the .mod only names, six times, once per placement's
# `OnUsed` field, and it does no more than make the player speak a conversation
# named by the placeable's tag, which this module does not ship either. So a
# converted use carries its verb and, most of the time, no
# words, and the game answers it with its own line (Game.NOTHING_YET). Where
# the scene makes the script's intent plain, this table says it in the
# module's voice, and the run reports every use it wrote: the words are this
# tool's, not the source's. A line may name the thing as {Name}, as a
# description may.
#
# One box in this module turns out to hold no use's message at all: what its
# script would have said is about the thing itself, and a thing's own words are
# its description rather than a verb's. That box is named in READ_AS_WORDS, and
# what is written here for it goes there instead.
WORDS = {
    # The tracks cross the scrub, and the same tracks stand at Stephano's camp.
    # The animal caught in the rope is the dog the tracks belong to - the
    # module's own creature, placed in this area with a conversation
    # (p1_f7_inj_dog: help it, leave it, or kill it) - and the line keeps to
    # what the module has: a dog, a rope, and tracks in two rooms, with nothing
    # here that is not a plot the author wrote. It belongs to the tracks rather
    # than to the room's own prose for the same reason: the tracks the dog left
    # are there whether or not the dog is, and who is standing in the scrub is
    # the records' to say and the game's to put into words
    # (nwn_area_text.json's notes).
    "tracks": {
        "use": "The tracks are fresh, and small: a dog's, and a rope has "
               "dragged beside them. They run between here and the camp.",
    },
}


# The boxes whose words are the thing's own rather than a use's message - keyed
# by the definition, the value the box the source would have spoken them on.
#
# The toolset's `Useable` box is the author saying a player may use this thing,
# and what a use comes to is the `OnUsed` script's business, which is why such a
# box is carried as a use and not as words (§2). Where that script has no
# business but to speak about the thing itself, what the author left is the
# thing's own words, and a thing's own words are its description: what a room
# offers a player who looks at it. So the words in WORDS for that definition are
# written as the description, and the box is not carried as a verb at all - a
# definition carrying both would be offered twice, once of them with nothing to
# say, a use being offered by what it is and not by what it says (§5).
#
# This is a reading rather than a carrying, so the run names every box it left
# behind, the way it names the words it wrote for one. The tracks are the whole
# of it: the module's one `Useable` box, and the one thing a room offers to look
# at with no verb beside it. Their `x1_tracks_used` is the stock Shadows of
# Undrentide one-liner, which does no more than make the player speak a
# conversation named by the placeable's own tag, and this module ships no
# conversation named `tracks` (§6) - so the box has nothing behind it here but
# the words about the tracks themselves, which is what the author's scene says
# and what WORDS keeps for it.
READ_AS_WORDS = {"tracks": "use"}


# A thing the author gave a conversation to, where that conversation is the whole
# of what he wrote about it - keyed by the resref the thing was placed from, and
# its value the conversation the thing carries.
#
# A placeable's `Conversation` box is the talk a player has with it, and a talk
# begins where an event on the thing begins it: nothing in this module begins
# one, so a box like this says nothing to anybody, and the run names every one it
# left behind. Where the conversation in it is a single line with no replies and
# no script behind it - the tree asks its question and the engine closes the
# dialogue - there is no talk in the box at all, only something the author wrote
# about the thing; and a thing's own words are its description, which is what a
# room offers a player who looks at it. That is READ_AS_WORDS' argument one box
# over, and the words are read out of the source's own conversation rather than
# written here.
#
# The scrub's orange tree is the whole of it: appearance 546 is "Tree, Orange,
# Large", and Caliban's ground's own orange tree carries its sentence as a
# Description - the author wrote about these two trees in the same voice, once in
# each box.
SPOKEN_AS_WORDS = {"x3_plc_treel017": "p1_f7_fruit_tree"}


# What a thing is asked to do because of the kind of thing it is, where the
# source ships no blueprint to carry a box of its own - keyed by the beginning of
# the resref, since a kind rather than one thing is what this is about.
#
# The boxes a placement carries are the area object's, and this tool reads them
# wherever the area placed the thing (`_verbs_the_source_offers`). What a source
# put *inside* something carries no box at all: an item in a chest is a
# TemplateResRef and four words, and the .uti it names is in NWN's data files
# rather than in the module, so a converted potion would be a name a room offers
# to look at and nothing else. But the kind is not in doubt - the source's own
# palette names its potions `nw_it_mpotion*`, which is exactly how NAMES reads a
# potion out of the resref - and a potion a player cannot drink is a potion this
# tool has misread rather than one the source withheld.
#
# So a kind here is given a use, and the use is the thing's last: `consumes` is
# stated as true, because a potion is not a thing with charges to spare but the
# thing its own use spends (ItemSchemas.md §8), and a potion that stayed in the
# inventory after being drunk would be a thing the game got wrong. How much a
# potion heals is a number of the source's, which this tool carries for no
# placement (the run counts them, #122), so the verb and its spending are
# stated and the effect waits: the drink is offered, it comes off, and the thing
# goes.
#
# What a kind is given is added to a definition that does not state that verb
# already, so a potion an area placed itself - which carries the area's own boxes
# as its uses - is offered those and the drink beside them. The run reports every
# definition this table gave a use to (verbs_from_the_kind).
VERBS_BY_KIND = {
    "nw_it_mpotion": {"id": "drink", "consumes": True},
}


# What the scripts on a conversation do, where this tool has to say it for the
# author - keyed by the script's own name, the way NAMES is keyed by a resref.
#
# A conversation is the one part of the source a document cannot carry whole: a
# .dlg does not only hold its lines and its choices, it names scripts for the
# engine to run - one on each opening, one on each entry, one on each reply,
# and one for the end of the conversation - and a module document has no
# scripts at all. Whether a script is even shipped does not help: what a script
# *does* is bytecode, and the source's own .nss beside it is a copy the engine
# never reads. So a converted conversation carries its words and its shape, and
# where a script on it changed something the words alone do not say, this table
# is the author's reading of it, written into the document in the document's
# own words. Everything the table does not read is left alone and listed in the
# run (report["scripts_not_read"], report["guards_not_read"]), because a
# converter that guessed at a script would be inventing the module.
#
# What may be said of a script here, and what it comes to in the document:
#
#   "sets"        {"flag": name, "is": n}   SetLocalInt on the player: the
#                                           space the script runs on gains a
#                                           SetFlag action.
#   "starts_when" {"flag": name, "is": n}   a starting link's guard: the option
#                                           into that opening gains `requires` -
#                                           this test, and what the guards before
#                                           it come to (see
#                                           _conversation_openings).
#   "starts_when" {"carries": id}            the same, for a guard that asks
#                                            HasItem: the option gains a
#                                            `carries` test naming the thing's
#                                            definition. A link's guard is read
#                                            here too, on the two links a way on
#                                            inside the conversation is made of
#                                            (see _the_condition_of_links).
#   "ends_with"   "leave"                   EscapeArea: the person carrying the
#                                           conversation gains a MovePerson
#                                           action on every space the
#                                           conversation can end in. Only
#                                           leaving is expressible, a document
#                                           being able to put a person in a
#                                           space it names: where a script
#                                           sends them somewhere, the run says
#                                           which waypoint it named.
#   "takes"       "leave"                   EscapeArea on one line of the
#                                           conversation rather than at its end:
#                                           the person is gone once that line is
#                                           said. An entry's line is the space
#                                           it is spoken on; a reply's line is
#                                           the player's, and the space it leads
#                                           on to is the entry that answers it,
#                                           so that is the space whose action
#                                           takes the person away.
#   "moves"       {"person": tag,           a move of a person, and of the play
#                  "to": [region,            where the line the player chose by
#                  location, space]}         says they go too. A document cannot
#                                           move somebody without naming a room,
#                                           so the waypoint a script names is read
#                                           for the way it is (the kelp shore's
#                                           walks, below): written as a MovePerson
#                                           action beside whatever else the line
#                                           does, the room they are sent to being
#                                           offered the talk they carry. The
#                                           sub-key "the_play_comes_along" true
#                                           makes the narration's own way on name
#                                           that room, the play travelling there
#                                           with them - the tool's reading of the
#                                           author's words, the source's script
#                                           moving the person alone.
#   "shows"       "the words"               a script whose whole effect is things
#                                           a player watched happen in the world
#                                           and the original never wrote down -
#                                           one person striking another, someone
#                                           walking off along the shore. What the
#                                           source shows cannot be carried by a
#                                           document - a module places a person
#                                           in a space and not at a point in one,
#                                           and it runs no script - so the words
#                                           here are this tool's, said in the
#                                           module's own voice, and the module's
#                                           notes say that they are (see _notes in
#                                           build_module). They become a space of
#                                           their own between the reply that runs
#                                           the script and where that reply leads,
#                                           with one way on, so the play sees what
#                                           happened before it hears the answer.
#   "kills"       "self"                    EffectDeath on the person the
#                                           conversation is with: the space that
#                                           line is spoken on gains a KillPerson
#                                           action. A death is not a departure -
#                                           the play keeps which of the two it was
#                                           - so it answers the conversation's own
#                                           ending where that would have walked
#                                           the person off, and the run says where
#                                           it did.
#   "wounds"      n                         EffectDamage on the player: the space
#                                           that line is spoken on gains a
#                                           DamagePlayer action taking n hit points
#                                           off the play-through. The source's
#                                           damage type is not carried - a
#                                           document has the one kind of wound -
#                                           and none is read off the script for it.
CONVERSATION_SCRIPTS = {
    # meetdog is the first thing the dog says: SetLocalInt(GetPCSpeaker(),
    # "WeMet", 1).
    "meetdog": {"sets": {"flag": "WeMet", "is": 1}},
    # metdog answers whether that flag is 1, and guards the *Bark* opening -
    # the line the dog has for a player it has already met.
    "metdog": {"starts_when": {"flag": "WeMet", "is": 1}},
    # rundoggy is the dog's EndConversation: EscapeArea(TRUE, "ESCAPE"), which
    # walks it to the waypoint tagged ESCAPE and takes it out of the area. It
    # is the end of the conversation, so it runs however the conversation ends,
    # and the dog's own last lines say the same thing ("it gets back up and
    # trots off into the rocks").
    "rundoggy": {"ends_with": "leave"},
    # deaddog_f7 is the kill: EffectDeath() with VFX_IMP_DEATH on OBJECT_SELF,
    # which here is the animal the conversation is with. It runs on the entry the
    # player's own line leads to ("You kill the animal for reasons best known to
    # yourself"), so the animal is dead as that line is read rather than merely
    # gone - and the same conversation's ending, rundoggy above, would otherwise
    # walk it off from there as it does from the other two. The dog's own words
    # are the same either way; what the document keeps is which of the two it was.
    "deaddog_f7": {"kills": "self"},
    # p1f4steph_exit is the reply that sends Stephano back to the ship -
    # EscapeArea(FALSE, "WP_npcExit"), whose source is in the module beside the
    # compiled copy. It is a line rather than the end of the conversation: the
    # offer to take him back is one of the things a player can say on three
    # lines of the conversation, and the line he answers it on is "Alright I
    # will meet with you back at the ship", which is where the document says he
    # goes. The other reply on those lines, p1f4stephstay, is the toolset's
    # empty script for "Say nothing." and does nothing, so it is left unread.
    "p1f4steph_exit": {"takes": "leave"},
    # The four scripts on the kelp-shore conversation: the sailor turns on
    # Trinculo and punches him, and then one of the two walks off along the
    # water's edge. Each one's own header is the author's summary of it
    # ("Sailor punches Trinculo once then walks away", "Trinculo heads back to
    # the ship"), which is what a player saw rather than what they were told.
    #
    # Three of them walk somebody to GetObjectByTag("WP_locI3toI4v2"), and every
    # one of the three calls that waypoint `oBeachWP` - the author's own name for
    # it, three times over. His placement says the hay field: measured off the
    # module the waypoint stands at (158.6, 61.0), inside the area transition
    # locI3toI4v2 (box x 157.7..159.4, y 53.2..67.2), and that trigger's own name
    # and its LinkedTo (WP_locI4toI3v2, in p1i4area) both say the crossing into
    # the hay field - every WP_*to* waypoint in this module stands inside the
    # trigger it is named for, which is what makes the pair a reading rather than
    # a coincidence. The tag follows the trigger; the name he gave the thing says
    # the beach.
    #
    # What a player reads says the beach too, and says which way to take it: the
    # line that sends Trinculo off is "(Go back to the boat with Trinculo)", its
    # sibling on the entry before it is "Let's return to the ship.", and this
    # module's own idea of the boat as a place to arrive at is f8_homebase, The
    # beach - WP_boatTeleportDest and WP_boatTeleportNPC stand there, and it is
    # there Sebastian says "I am content back at the boat <FullName>."
    # (p1d0seb_telenpc, below). The entry the sailor's walk-away leads on to says
    # he has gone - "The sailor has ofishally left." - and not which way he went.
    # So the walk is read as the beach, which is the author's own name for the
    # waypoint and the words a player chooses by, rather than the tag and the
    # trigger he placed it in; the run says which reading this is.
    #
    # And two of the three lines that send Trinculo off take the play with him:
    # "(Go back to the boat with Trinculo)" says with him, and "Let's return to
    # the ship." says the player is one of the returners. The source's own script
    # moves Trinculo alone and names no player, so the play's travelling is this
    # tool's reading of the author's own words - written the way a choice that
    # carries the player anywhere in a document is written, as the narration's own
    # way on naming the room (Game.change_node travels the play to a space of
    # another location), so that the play and the person it followed land in the
    # same place and cannot come apart.
    #
    # So these are read as moves and not as show alone.
    #	p1i3s_s_punch_t: punches Trinculo. The conversation pauses on it
    #		(ActionPauseConversation), so the reply it runs on is the first of the
    #		two ways the fight starts, and the entry it leads on to answers it.
    #		Nobody walks anywhere, so this one is show alone.
    "p1i3s_s_punch_t": {"shows": "The sailor turns on Trinculo and lands a punch on him."},
    #	p1i3s_s_pnch_wlk: the same punch, and then the sailor walks away.
    "p1i3s_s_pnch_wlk": {"shows": "The sailor lands a punch on Trinculo and walks off "
                                  "along the water's edge.",
                         "moves": {"person": "SAILOR",
                                   "to": ["Ilmatar", "The beach", "The_beach_hub"]}},
    #	p1i3s_s_wlk_away: the sailor walks away, this time having done nothing.
    "p1i3s_s_wlk_away": {"shows": "The sailor walks off along the water's edge.",
                         "moves": {"person": "SAILOR",
                                   "to": ["Ilmatar", "The beach", "The_beach_hub"]}},
    #	p1i3s_t_wlk_away: Trinculo is the one who goes, and by force
    #		(ActionForceMoveToObject) rather than of his own accord - and the play
    #		goes with him, the line that sends him off saying so.
    "p1i3s_t_wlk_away": {"shows": "Trinculo sets off along the water's edge, making "
                                  "for the ship.",
                         "moves": {"person": "TRINCULO",
                                   "to": ["Ilmatar", "The beach", "The_beach_hub"],
                                   "the_play_comes_along": True}},
    # Sebastian's own three, on the conversation where he runs up on the player.
    # p1d10seb_settalk is the first thing he does: SetLocalInt(GetPCSpeaker(),
    # "iTalkedToSebastian", 1), on the entry where he has run up and been
    # recognised - so the first talk is what puts the play-through in the state
    # the next opening answers.
    "p1d10seb_settalk": {"sets": {"flag": "iTalkedToSebastian", "is": 1}},
    # p1d10seb_talked answers whether that flag is 1, and guards the opening he
    # has for a player he has already spoken to ("More of you, <FullName>. I'm
    # out of patience.").
    "p1d10seb_talked": {"starts_when": {"flag": "iTalkedToSebastian", "is": 1}},
    # p1d10seb_atboat answers whether iGoneToBoat is 1, and guards the opening
    # for a Sebastian who has been taken back to the boat ("I am content back at
    # the boat <FullName>."). Two scripts set that flag and this tool reads one
    # of them: p1d0seb_telenpc, below, which runs on the line where the player
    # agrees to take him with them, and p1d0seb_teleport, which is attached to
    # one of the *replies* of that conversation. A reply's script is read here
    # for what it shows and for taking a person away ("takes"), and never for
    # what it sets: a reply is an option of the document and an option acts
    # nowhere, so what p1d0seb_teleport sets has no space to be set on and the
    # run counts it among the scripts on the conversation it had no reading for.
    "p1d10seb_atboat": {"starts_when": {"flag": "iGoneToBoat", "is": 1}},
    # p1d0seb_telenpc is the other one, and the reason the list of actions
    # exists: SetLocalInt(GetPCSpeaker(), "iGoneToBoat", 1) and then
    # ActionJumpToLocation(GetObjectByTag("p1D10Sebastian"),
    # WP_boatTeleportNPC) - the flag the opening above answers, and Sebastian
    # sent to the waypoint. Two things on one line, which one action could not
    # say: the document writes both, in this order, and the second is a move
    # like any other. Both boat waypoints are in f8_homebase (The beach), which
    # is where he is sent and so where he is spoken to from then on - see
    # _where_a_script_sends_them.
    "p1d0seb_telenpc": {
        "sets": {"flag": "iGoneToBoat", "is": 1},
        "moves": {"person": "p1D10Sebastian",
                  "to": ["Ilmatar", "The beach", "The_beach_hub"]},
    },
    # p1d10seb_hit is Sebastian's punch: EffectDamage(1, DAMAGE_TYPE_BLUDGEONING)
    # on GetPCSpeaker(), one point off the player. It runs on the entry the
    # player's own line leads to when they stand still and take it ("You tense up
    # and get ready for the blow. You get punched, but you figured out..."),
    # which is one of the two ways past him at the start of the conversation: the
    # other, stepping aside, runs p1d0_impactsound and costs nothing.
    "p1d10seb_hit": {"wounds": 1},
    # The guards the module's own second openings turn on, and the scripts that
    # set what they ask about. Alonso's conversation and the katana's are the
    # same shape twice: the opening for a player who has not spoken to them yet
    # asks nothing, and the line it starts on - alanso2, at_katana_add01 - gives
    # nFirstTimeTalked 1, so the other opening, the one alanso1 and
    # sc_katana_add01 guard, is where the second meeting begins. sc_001 guards
    # the same state on b11convokingal, where it is the *second* link and the
    # first asks nothing, so the engine never reads it: the run says which
    # openings that leaves out (_conversation_openings).
    "alanso2": {"sets": {"flag": "nFirstTimeTalked", "is": 1}},
    "at_katana_add01": {"sets": {"flag": "nFirstTimeTalked", "is": 1}},
    "alanso1": {"starts_when": {"flag": "nFirstTimeTalked", "is": 1}},
    "sc_001": {"starts_when": {"flag": "nFirstTimeTalked", "is": 1}},
    "sc_katana_add01": {"starts_when": {"flag": "nFirstTimeTalked", "is": 1}},
    # Trinculo's is the same shape with a number of its own. p1i3s_trnc1 is the
    # line the conversation opens on the first time, and it gives trinculoQuest
    # 100; p1i3s_trnc2 guards the opening for a player who has heard him out
    # ("The sailor has ofishally left."). Nothing else in the module gives that
    # flag anything, which is what lets the guard's own opening be written - see
    # _what_a_guard_is_not.
    "p1i3s_trnc1": {"sets": {"flag": "trinculoQuest", "is": 100}},
    "p1i3s_trnc2": {"starts_when": {"flag": "trinculoQuest", "is": 100}},
    # b11journalscript is the one guard in the module that asks about a thing
    # rather than a flag: HasItem(GetPCSpeaker(), "b11PlotJournal"), which is the
    # author's test for whether the play has found Odd Journal. It guards six
    # links, none of them a starting one - three of b11convokingal's lines
    # (entry 0 to reply 0, entry 5 to reply 5, reply 5 to entry 6) and two of
    # fixed_alanso's (entry 1 to reply 3, entry 5 to reply 8) - so before the
    # links were read at all it was dropped without a word. The journal it names
    # is a thing definition in the module (b11plotjournal, which the source's
    # b11PlotJournal.uti is named for), and the condition is written on the
    # option the guarded link offers. The id written here is the document's own -
    # what the definition is called, not the tag the source files it under - so a
    # run whose items are named otherwise is refused by --check rather than
    # carrying a condition that names nothing.
    "b11journalscript": {"starts_when": {"carries": "b11plotjournal"}},
}


# A conversation whose endings take the person away, where the module says so
# with a script that nothing carries - keyed by the .dlg it is, saying who the
# person is.
#
# The table above reads the scripts a conversation *names*: the engine runs
# those, and the .dlg is where they are attached. Caliban is the other way
# round. The module ships the toolset's own "NPC leaves area after
# conversation" pair for him - calibanfruitpath, EscapeArea(FALSE,
# WP_CALIBAN_F6), a walk, and calibantreef6, the same call running - and
# attaches neither to anything: his conversation names no script at all, no
# object in any area carries either, and the waypoint they name, WP_CALIBAN_F6,
# is in no area of the module, where the only Caliban waypoint shipped is
# WP_CALIBAN_01, where he stands. So the author wrote the ending and never
# wired it, and what he wrote is what is read: the conversation's endings take
# him out of the module, which is what the dog's EscapeArea comes to (the table
# above, and ScriptsAndState.md §5). Nothing here is read off the scripts'
# names - the scripts were read, and they say EscapeArea for Caliban, the man
# the conversation is with.
LEAVING_CONVERSATIONS = {
    "calibanf6": "CALIBAN",
}


# One person the source built twice: two NWN objects, in two areas, under two
# tags - and one character in the play. A tag names one person (the module
# schema's q10, decided 2026-12-31), so a person is placed once and moved, and
# this table says which of the source's two objects is the person and where the
# other one puts them.
#
# The source does this because NWN builds an area's cast when the area loads: a
# character who is to stand in two places is an object in each. For two of the
# three the source's own scripts tie them - `p1i3s_t_wlk_away` moves the kelp
# shore's TRINCULO to the beach, `p1f4steph_exit` takes the camp's NPC_Stephano
# out of the module - while for the King nothing names either tag, so that pair
# is read from the names alone. Reading each pair as one person is this table's
# reading either way. Each row says the tag that stays, the tag that is the same
# person placed again, the space the play leaves the first placement by, and the
# region, location and space the later placement stands in: the person starts
# where the first placement stands and is moved there by a MovePerson on that
# departure, guarded as a first arrival (see _one_person).
#
# It is the tool's reading and not the source's statement, so the module's own
# notes say that it is (_notes), and the run names every pair it merged
# (report["one_person"]).
ONE_PERSON = [
    # The ship's own King Alonso, who is the King at the Great Hall - placed
    # there under the author's own spelling of the tag, KingAlanso.
    {"stay": "KingAlonso", "duplicate": "KingAlanso", "from": "The_beach_hub",
     "then": ("Ilmatar", "The Great Hall", "The_Great_Hall_hub")},
    # Trinculo, below decks at the start, and the Trinculo of the kelp shore.
    {"stay": "Trinculo", "duplicate": "TRINCULO", "from": "The_beach_hub",
     "then": ("Ilmatar", "The kelp shore", "The_kelp_shore_hub")},
    # Stephano, below decks at the start, and the Stephano of his camp.
    {"stay": "Stephano", "duplicate": "NPC_Stephano", "from": "The_beach_hub",
     "then": ("Ilmatar", "Stephano's camp", "Stephano's_camp_hub")},
]


# The actions that name a person already standing in the module, so that a tag
# renamed by ONE_PERSON is renamed in them. SpawnPerson is not here: it brings a
# person in who is not in the module yet, and its first parameter is a new tag
# rather than a name to look up.
ONE_PERSON_VERBS = ("MovePerson", "KillPerson", "Speak")


# What the author's own words do, where no script does it - keyed by the
# conversation and the position of the entry in it, saying what the play comes to
# carry. Everything else the table above reads is a script the engine would have
# run; this is the other case, and the rarer one: a line that says a thing
# changed hands and no script behind it at all.
#
# It is the tool's reading of the words and not the source's statement, so the
# module's own notes say that it is (build_module, _notes), and the run names
# every one it wrote (report["given_by_the_words"]).
GIVEN_BY_THE_WORDS = {
    # "You dig around in the mud and pull out a key. You don't know what it is
    # for." - figure2's second entry, and the module's only word on where the
    # castle key is. The chest in the great hall is locked and names that key
    # (castlekey), and the key is placed nowhere and given by no script: the
    # author wrote the discovery and never wired it. So this is where the play
    # comes to carry it, and the chain the author meant closes - the scene, the
    # key, the chest, Odd Journal inside it, and the five lines of
    # b11convokingal and fixed_alanso that b11journalscript guards.
    "figure2": {1: "castlekey"},
}


# A conversation nothing carries, which the module's own words put somewhere -
# keyed by the .dlg, saying the area it happens in. The engine opens such a
# conversation from a script, and the author never wrote one; what is left is
# where the scene's own words say it is. A conversation named here is offered in
# that area by its opening line, unguarded, and the run says it was placed by the
# words rather than by a carrier (report["conversations_placed_by_the_words"]).
CONVERSATIONS_THE_WORDS_PLACE = {
    # "You approach the trees where the figure was" - and the figure is Ariel,
    # whose own conversation (figure1) is carried by ARIEL_E9 in p1e9v2, The
    # woods. So the scene follows that one and happens in the same area. Nothing
    # in the module names figure2 at all: no area field, no blueprint, no script,
    # and no entry or reply of it carries one either.
    "figure2": "p1e9v2",
}


# What a script on a creature does, where this tool has to say it for the author
# - keyed by the script's own name, the way CONVERSATION_SCRIPTS is.
#
# The table above reads the scripts a *conversation* names; this one reads the
# scripts a creature carries, on its placement or on the blueprint it was placed
# from, and it exists because the source says something through a creature's
# events that a document has no other way to carry. A creature's events are the
# engine's own hooks - OnSpawn, OnPerception, OnHeartbeat and the rest
# (CREATURE_EVENTS) - and every one of them is bytecode, so what a document can
# say is only what the author meant by it.
#
# What may be said of a script here, and what it comes to in the document:
#
#   "says"     "<line>"   ActionSpeakString: the person says the line as the
#                         player arrives. A document has no event to hang a line
#                         on, and the source's own mechanism is OnPerception -
#                         which fires every time they notice the player, which is
#                         every arrival - so it is written as an unguarded
#                         `Speak` among the space's arrival actions (see the
#                         arrival sequence in Documentation/ScriptsAndState.md).
#   "unseen"   True       a permanent invisibility: the person is not named among
#                         the people of the room they stand in, and everything
#                         else about them stands - their talk is still offered,
#                         and a condition asking for them still holds. Written as
#                         `hidden` on the occupant (ModuleText.here_lines).
#   "speaks_first"  True  ActionStartConversation: the person begins the
#                         conversation they carry as the player arrives, once -
#                         the same guarded arrival a script that spawns somebody
#                         into a room gets (the `spawned` loop in build_module).
#                         Only a person who carries a conversation can be given
#                         it, since the conversation is the one they carry.
#
# Everything the table does not read, that is not one of NWN's own handlers, is
# named in the run (report["creature_scripts_not_read"]) - which is what makes
# the next one visible rather than silent, the same reason CONVERSATION_SCRIPTS
# has its two report lines. NWN's own are the stock event handlers a palette
# creature carries: `nw_c2_*` on the older blueprints, `x2_def_*` on the
# expansion ones, `x0_*` on the toolset's own.
CREATURE_SCRIPTS = {
    # ariel_e9stealth is ARIEL_E9's OnSpawn: EffectInvisibility of the permanent
    # kind, applied to herself. She stands in The woods, and the room named her
    # among the people there as though a player could see her.
    "ariel_e9stealth": {"unseen": True},
    # ariel_e9 is her OnPerception: ActionStartConversation on herself, which
    # begins figure1 - the conversation she carries. So she speaks before she is
    # spoken to, and the room she stands in is entered by her voice. She is
    # invisible besides (above), and the two together are the whole of her part:
    # a player is addressed by somebody the room does not name.
    "ariel_e9": {"speaks_first": True},
    # p1_g1_tut_trintk is the ship's Trinculo's OnPerception, and its whole
    # effect is one line: "Come talk to me!".
    "p1_g1_tut_trintk": {"says": "Come talk to me!"},
    # p1i3scrpt_sailor is the kelp shore's Sailor's, on the same terms:
    # "Choose your next words wisely, Trinculo.." - the author's own spelling,
    # two stops and all.
    "p1i3scrpt_sailor": {"says": "Choose your next words wisely, Trinculo.."},
}

# What NWN's own creature scripts are called: the prefixes a stock handler begins
# with, on the three palettes the module draws from. A script beginning with one
# of these is the engine's own default for an event and says nothing about this
# module, so the run does not name it (report["creature_scripts_not_read"]).
STOCK_SCRIPT_PREFIXES = ("nw_c2_", "x2_def_", "x0_")


def _script_on_a_creature(name):
    """What CREATURE_SCRIPTS says a creature's script does, or {} for one it cannot."""
    return CREATURE_SCRIPTS.get(str(name or "").strip(), {})


def _the_creature_scripts_not_read(events, dialogues, report):
    """Name every script on a creature that nothing in this tool reads.

    A creature's `ScriptDialogue` is not a script at all when it names a dialogue
    the module holds - the tutorial areas put their conversation there and leave
    `Conversation` empty (_conversation_of) - so those are passed over: they are
    read, as conversations. Everything else that the table above has no reading
    for, and that is not one of NWN's own handlers, is named once.
    """
    for field, name in sorted(events.items()):
        name = str(name or "").strip()
        if not name or name.startswith(STOCK_SCRIPT_PREFIXES):
            continue
        if field == "ScriptDialogue" and name in dialogues:
            continue
        if _script_on_a_creature(name):
            continue
        report["creature_scripts_not_read"].add(name)


def _script_of_the_table(name):
    """What CONVERSATION_SCRIPTS says a script does, or {} for one it cannot."""
    return CONVERSATION_SCRIPTS.get(str(name or "").strip(), {})


def _who_a_script_sends(name):
    """Who a script sends somewhere, as [{person, to}] - [] for one that sends nobody.

    `to` is the region, location and space they are sent to, as a MovePerson
    action gives them, and `the_play_comes_along` is true where the table reads
    the play as travelling with them - the line the player chose by saying they
    go too. A script may do this beside something else - the flag it sets, the
    line it runs on - which is what a space's list of actions is for.
    """
    told = _script_of_the_table(name).get("moves")
    if not told:
        return []
    return [{"person": str(told["person"]),
             "to": [str(part) for part in told["to"]],
             "the_play_comes_along": bool(told.get("the_play_comes_along"))}]


def _add_a_move(record, sent):
    """Write a MovePerson on a record of the document, for `sent` = {person, to}.

    A record that already moves that person is left alone: two moves of one
    person on one line is a thing the source cannot mean, and the first is the
    one that happens (Game._run_actions runs the list in order).
    """
    params = [str(sent["person"])] + [str(part) for part in sent.get("to") or []]
    for action in record["actions"]:
        if action["action"] == "MovePerson" \
                and action["action_params"][:1] == params[:1]:
            return
    record["actions"].append({"action": "MovePerson", "action_params": params})


def _record_scripts(dialogue, report):
    """Count the scripts a conversation names, and say which are not read."""
    named = [entry.get("script") for entry in dialogue.get("entries") or []]
    named += [reply.get("script") for reply in dialogue.get("replies") or []]
    named += list(dialogue.get("starting_scripts") or [])
    named += list(dialogue.get("end_scripts") or [])
    for name in sorted({str(s).strip() for s in named if str(s or "").strip()}):
        if _script_of_the_table(name):
            report["scripts_from_the_table"].add(name)
        else:
            report["scripts_not_read"].add(name)


def _values_the_table_gives(flag):
    """Every number the table's own scripts give a flag, as a set.

    What a flag can hold, as far as this tool can see. A script the table does
    not read may give it anything, which is why a guard whose flag is not here
    is one this tool cannot answer for.
    """
    return {int(what["sets"]["is"]) for what in CONVERSATION_SCRIPTS.values()
            if (what.get("sets") or {}).get("flag") == flag}


def _what_a_guard_is_not(guard):
    """The test that says a guard's own is not the case, where a document can.

    A guard this table reads asks whether a flag is one value, and what the
    engine does with the answer is take the first opening whose guard passes -
    so every opening below one asks that that one did not pass. What "did not
    pass" is in a document is the flag holding 0, which is what a flag nothing
    has set reads as.

    That is the whole answer where the guard asks for 1, which is every guard
    here but Trinculo's: a script that sets a flag sets it to one number, so the
    flag is either 1 or unset. Trinculo's asks for 100, and the same answer holds
    there only because the table reads the script that sets it - p1i3s_trnc1
    gives trinculoQuest 100 and nothing else gives it anything, so the flag is
    either 100 or unset. Where the table reads no such script, or reads one
    giving the flag a different number, the answer is None and the caller says
    so.
    """
    if int(guard["is"]) == 1:
        return {"flag": guard["flag"], "is": 0}
    if _values_the_table_gives(guard["flag"]) == {int(guard["is"])}:
        return {"flag": guard["flag"], "is": 0}
    return None


def _conversation_openings(dialogue, where, report):
    """Where a conversation can be entered, as [(entry index, [flag tests])].

    The original lists its openings in order, each with a script that says
    whether that way in is open, and the engine plays the first whose guard
    passes. A document has no scripts and no rule giving one option priority
    over another, so an opening is written as the option's own `requires` -
    a condition, and not an order:

    * a guarded opening asks for what its guard asks for;
    * every opening asks too that no guard before it passes, which is what the
      original's order comes to for a listener: the engine would have taken the
      earlier way in. A guard asking whether a flag is 1 is not answered by a
      flag holding anything else - a flag nothing has set reads as 0 - so what
      such a guard is not is one more test in the same condition, and an
      opening's condition is the whole of the state it belongs to rather than
      the openings being ranked against each other;
    * an opening listed below one that asks nothing is left out: a link that asks
      nothing always passes, so the engine never reads past it and nothing below
      it is ever reached. The run names each one it dropped
      (report["openings_never_reached"]) - the source's own author wrote the list
      that way, and what the module keeps is the one way in the original had;
    * a conversation this cannot be said of - a guard this table does not read,
      or one asking for a number whose "not" a document cannot write (see
      _what_a_guard_is_not) - is left as it was, opening where the original
      lists its first entry, and the run names the dialogue and the guard
      (report["guards_not_read"]), which is where the author puts the next
      script into the table.

    `where` names the conversation and the place it happens in, for the report.
    """
    starting = list(dialogue.get("starting") or [])
    guards = list(dialogue.get("starting_scripts") or [])
    while len(guards) < len(starting):
        guards.append("")
    if not starting:
        return [(0, [])]

    links, unread = [], []
    for at, index in enumerate(starting):
        name = guards[at]
        if not name:
            links.append({"index": index, "guard": None})
            continue
        guard = _script_of_the_table(name).get("starts_when")
        if guard:
            links.append({"index": index, "guard": guard})
        else:
            unread.append(name)
    if unread:
        for name in unread:
            report["guards_not_read"].append("%s guarding %s" % (name, where))
        return [(starting[0], [])]

    openings, asked_nothing = [], False
    for at, link in enumerate(links):
        if asked_nothing:
            # An opening below one that asks nothing: the engine takes the first
            # link whose guard passes, and a link that asks nothing always
            # passes, so this one and every one below it is never reached. The
            # original lists them all the same, and the run says which it left
            # out rather than writing a way in that nothing can take.
            report["openings_never_reached"].append(
                "entry %d of %s" % (link["index"], where))
            continue
        tests = [link["guard"]] if link["guard"] else []
        # Every opening asks too that none before it passed, which is what the
        # original's order comes to. Each of them asks something: a link that
        # asks nothing ends the list, above.
        for ahead in links[:at]:
            not_it = _what_a_guard_is_not(ahead["guard"])
            if not_it is None:
                # A guard whose flag can hold more than the one number: what the
                # engine would reach is then neither condition a document has.
                report["guards_not_read"].append(
                    "the opening guarded by %s in %s" % (ahead["guard"]["flag"], where))
                return [(starting[0], [])]
            tests.append(not_it)
        openings.append((link["index"], tests))
        asked_nothing = link["guard"] is None
    return openings


# The option that offers a conversation: the conversation's own id and the entry
# it opens on, which is where the original's StartingList put the ways in. A
# condition on an option is a filter, not a choice the game orders: two options
# for one conversation are written with conditions that cannot both hold, which
# is what the original's ordered StartingList comes to for a listener. Each
# condition states the whole of the state its opening belongs to, so which of
# the two a play-through sees does not depend on the order they are written in.
#
# One test is the `flag` with `is` every converted module already uses; asking
# several is `flags`, the same test written down once per question, all of which
# must hold. The other test is `carries`, the id of a thing definition the module
# holds - a test about the play-through rather than about the world, which is
# what a script asking HasItem asks.
def _a_condition(requires, occupant=None, first_arrival=False):
    """The condition a choice and an action both carry, written once.

    A conversation's opening is offered to the player as an option and, where a
    script walked them into it, begun by an action as well (SpawnPerson /
    StartConversation). The two have to ask the same thing: written apart, a
    play-through could be shown a way to talk that the arrival does not take, or
    have a talk begin that its own choices do not offer.

    `requires` is the tests the guard came to, each a `{"flag", "is"}` or a
    `{"carries"}` (see _the_condition_of_links and CONVERSATION_SCRIPTS).
    `occupant` asks that the person be here - the module does not offer to speak
    to someone who is not, nor begin a talk with them. `first_arrival` adds the
    test that this room has not been shown before, which is what makes an
    arrival happen once, the way the original's area OnEnter script did: the
    mark is read before the room is shown, so the first arrival sees false and
    every later one true (Game._requires_holds).
    """
    condition = {}
    if occupant:
        condition["occupant"] = occupant
    carried = [test for test in (requires or []) if "carries" in test]
    tests = [{"flag": str(test["flag"]), "is": int(test["is"])}
             for test in (requires or []) if "flag" in test]
    if carried:
        # One carried thing is what a document states: two of them would be a
        # test no source script here writes, and a condition is not the place to
        # invent one.
        condition["carries"] = str(carried[0]["carries"])
    if len(tests) == 1:
        condition["flag"] = tests[0]["flag"]
        condition["is"] = tests[0]["is"]
    elif tests:
        condition["flags"] = tests
    if first_arrival:
        condition["visited"] = False
    return condition


def _conversation_option(label, resref, index, requires, occupant=None):
    # The entry is named by its own id, which is what the conversation states; the
    # resref beside it scopes the reference to this talk.
    option = {"label": label, "conversation": resref, "entry": "e%02d" % index}
    condition = _a_condition(requires, occupant)
    if condition:
        option["requires"] = condition
    return option


def _the_condition_of_links(guards, where, report):
    """What the guards on one way through a conversation come to, as a condition.

    A way on inside a conversation is two links - the line that offers a reply and
    the reply that leads to an entry - and each may carry its own `Active` guard,
    which the engine runs before it offers that way. An option asks what both
    ask, read the same way an opening is (CONVERSATION_SCRIPTS, "starts_when"),
    and returns {} where neither asks anything.

    A guard this tool has no reading for leaves the whole way unguarded and is
    named in the run (report["guards_not_read"]): an option that cannot ask is
    better play than a player's line that has gone missing. `where` names the
    line the way the game plays it, for the report.
    """
    tests = []
    for name in guards:
        if not name:
            continue
        guard = _script_of_the_table(name).get("starts_when")
        if not guard:
            report["guards_not_read"].append("%s guarding %s" % (name, where))
            return {}
        tests.append(guard)
    return _a_condition(tests)


def _the_guards_beside(record, key, count):
    """The guard names standing beside a list of indices, padded to its length.

    A dialogue's records keep each link's guard in a list parallel to its index
    (read_dialogue). A record written by hand, or by a reading older than this
    one, may keep none: a link with no guard name is a link that asks nothing,
    which is what the empty name stands for.
    """
    names = list(record.get(key) or [])
    while len(names) < count:
        names.append("")
    return names[:count]


def _name_from_the_table(definitions, report, counted_as):
    """Name the definitions the source could not, from NAMES.

    Called by both catalogues, last, once every definition exists and every name
    the module itself carries has been written.

    What it named is kept as ids rather than counted, so that a count still
    means the same after the document is pruned of what nothing reaches: the
    "no name in the source" count is the definitions still unnamed plus these
    (_prune_to_what_is_named).
    """
    for identifier, record in definitions.items():
        if "name" in record or identifier not in NAMES:
            continue
        record["name"] = {"default": NAMES[identifier]}
        report[counted_as].add(identifier)


def _words_from_the_table(definitions, report):
    """Give a use - or a thing - the words WORDS holds for it, where the source has none.

    Called once the verbs are written, since a use is what words hang on. A use
    is given the message it would have spoken in (`uses[].description.success`);
    a definition whose box is read as the thing's own words (READ_AS_WORDS) is
    given them as its description instead, which is what a room offers a player
    to look at a thing with, and that box's words go nowhere else. Only those
    words are touched: a thing the module wrote about itself keeps its own
    description, and a thing a room holds for its verb alone stays a thing with
    no description, and is offered the same way.
    """
    for identifier, record in definitions.items():
        if identifier not in WORDS:
            continue
        spelled_out = WORDS[identifier]
        own_box = READ_AS_WORDS.get(identifier)
        if own_box and spelled_out.get(own_box) and not record.get("description"):
            record["description"] = {"default": spelled_out[own_box]}
            report["described_from_the_table"].add(identifier)
        for use in record.get("uses") or []:
            verb = str(use.get("id", "")).strip()
            if verb == own_box:
                continue    # these words went on the thing itself, above
            said = spelled_out.get(verb)
            if not said:
                continue
            use["description"] = {"success": {"default": said}}
            report["words_from_the_table"].add("%s/%s" % (identifier, verb))


def _the_tools_own_words(definitions, item_text, report):
    """Describe the things the source described with nothing, from ITEM_TEXT.

    The last word written about a thing, and the only one this tool writes
    itself. Every other description in a definition is the author's - his own
    blueprint's `Description`, his line on a placement read as words about the
    thing it sits on (SPOKEN_AS_WORDS), the words behind one of its uses
    (WORDS) - so this runs after all of them and writes only where they left
    nothing. A thing the source described keeps the source's words: a paragraph
    of this tool's is never put over the author's.

    What it is for: the original's items are described by the base game rather
    than by this module - a stock item's blueprint names a line in the game's
    shared text table instead of spelling it out, and that line is BioWare's
    writing about BioWare's adventure - and this tool reads the module and not
    the installation, so no such line is reachable. An item the author described
    with nothing would then reach a player as a name and no more, which is
    thinner than the original played. The words here are what this tool can say
    for itself about what the thing is and what it was made to do, in the
    module's voice, and they are the author's to rewrite.

    Keyed by the definition's id, not by a resref, because these are words about
    the thing in the document rather than about a blueprint in the source: one
    id may be reached by several resrefs, and a definition is what a room offers
    a player. An entry naming a definition the module does not hold is reported
    rather than ignored, so a misspelling does not quietly lose its words.
    """
    if not item_text:
        return
    held = {record["id"]: record for record in definitions}
    for identifier, words in sorted(item_text.items()):
        written = words.get("description")
        if not written:
            continue
        record = held.get(identifier)
        if record is None:
            report["item_words_for_no_definition"].add(identifier)
            continue
        if record.get("description"):
            report["item_words_not_written"].add(identifier)
            continue
        record["description"] = {"default": written}
        report["described_by_the_tool"][identifier] = written


def _the_words_a_thing_speaks(contents, dialogues, report):
    """Read a thing's own conversation as words about the thing (SPOKEN_AS_WORDS).

    The line is copied onto the placement that carries it - the one whose own
    `Conversation` box names this conversation, which is the fact the source
    states and the only thing that tells one orange tree from another - and every
    rule after this one follows from there: a thing the author wrote words about
    is a thing a space holds (_held_in_a_space), and the words are the
    definition's, and so the kind's. Nothing is written here that the source does
    not say - the words are the author's own line, and the box is on the
    placement he put it on.

    Returns the conversations it read, so that a line read this way stands in one
    place: a conversation whose only line is now the thing's description is not
    also written out as a conversation nothing can reach.

    A conversation that is more than that is left alone and named in the report.
    A talk with replies in it, or with a script behind it, is a talk, and turning
    one into a description would be this tool writing the author's scene for him.
    So is a placement that states a description of its own, and a conversation no
    placement's box names: one sentence of the author's is not replaced by
    another, and a line nothing carries stands nowhere.
    """
    read = set()
    for resref, convo in sorted(SPOKEN_AS_WORDS.items()):
        said = dialogues.get(convo) or {}
        entries = said.get("entries") or []
        line = str(entries[0].get("text") or "").strip() if len(entries) == 1 else ""
        alone = bool(line) and not said.get("replies") and not said.get("end_scripts")\
            and len(said.get("starting") or []) == 1\
            and not [s for s in said.get("starting_scripts") or [] if str(s).strip()]\
            and not str(entries[0].get("script") or "").strip()
        if not alone:
            report["spoken_as_words_refused"].append(
                "%s: %s is not one line with nothing behind it" % (resref, convo))
            continue
        #Read placement by placement, and by the box rather than by the resref:
        #the module places this tree five times over four areas - Caliban's ground
        #and the camp among them - and the author wrote his one line on the one in
        #the scrub. Matching the resref would put that line on every orange tree a
        #space holds, which is a description of the kind and not of the placement
        #the box sits on.
        carried = False
        for area in sorted(contents):
            for thing in contents[area].get("placeables", []):
                if str(thing.get("Conversation") or "").strip().lower() != convo.lower():
                    continue
                carried = True
                #A placement that already states its own Description has the
                #author's words on it already, and those are the ones a player
                #reads: one sentence of his is not replaced by another.
                if str(thing.get("Description") or "").strip():
                    report["spoken_as_words_refused"].append(
                        "%s in %s: the placement states its own description, so its "
                        "`Conversation` was left as the talk it is" % (resref, area))
                    continue
                thing["Description"] = line
                read.add(convo)
                report["words_a_thing_speaks"].append(
                    '%s on %s in %s: "%s"' % (convo, resref, area, line))
        if not carried:
            report["spoken_as_words_refused"].append(
                "%s: nothing carries %s, so its line stands nowhere" % (resref, convo))
    return read


def _catalogue(blueprints, contents, report):
    """The module's item definitions, as the items subschema states one.

    Returns (definitions, by_resref), the second mapping a blueprint's resref to
    the id of the definition it is, so that a placement can be written as a
    reference to it.

    What goes in is what the module itself says:

    * a blueprint the module ships (.uti) is a definition when something in the
      document names it, and not otherwise: the castle key is never put in a
      room, and is defined because a chest's lock asks for it by name
      (`requires.carries`). A shipped blueprint nothing places and nothing
      names is left out (see _prune_to_what_is_named);
    * whether the kind is a player's to pick up at all is stated on the
      definition, and the source draws that line by object type: an item
      blueprint is a thing of the hand, while a container or a piece of scenery
      the area places is a piece of the place. So `takeable` is written on what
      the module ships as a .uti and on what is found held inside something, and
      not on a container, a door or scenery. A placement states its own answer
      over the kind's where the source held the thing inside something, and the
      economy hangs on this answer (ItemSchemas.md §4, ModuleSchemas.md §4);
    * what a takeable kind is worth is stated on the definition too: its
      `economy.cost` is the source's own `Cost` - the number it writes on every
      thing it places, and on the blueprints it ships - and its `economy.weight`
      is the base item's, out of TENTHS_BY_BASE_ITEM, because the source states
      no weight anywhere. The unit of neither is settled yet (ItemSchemas.md
      §11 q8), so both are carried as the source's own numbers;
    * a container the module places is a definition too, because a container's
      contents are placements inside it and a placement names a definition. NWN
      ships no blueprint for this module's chests, so the thing placed is the only
      word there is: its tag is the id, the name it was placed under is the name,
      and HasInventory is the container aspect;
    * a thing the author made something of is a definition whether or not it
      holds anything itself: a room offers a thing by what it can answer with, so
      the scenery a space would not otherwise record - a stone door, a fruit tree
      the author wrote about, the tracks he lets a player follow - is a thing it
      holds, and is defined here by the source's own resref like anything else
      the module ships no blueprint for. The words an author wrote on one
      placement are the definition's, and so the kind's;
    * a thing's other verbs are the definition's too, since the boxes behind them
      are what the author ticked on the thing rather than words he wrote about
      it, and a definition is where a thing's verbs live (ItemSchemas.md §8). A
      converted verb carries no words at all: the original's `OnUsed` script is
      not something a module document can run, and nothing here invents prose for
      it. What the game says when a use has no words is the game's business
      (ScriptsAndState.md §5);
    * a blueprint the module does not ship is defined all the same, because the
      document is self-contained: a reference out of it would be a reference into
      somebody else's catalogue, and nothing outside the file can say what is
      there. The id is the source's own resref, the only handle a blueprint this
      module never authored has. Its words are the source's where the source has
      any and absent where it does not - NWN's stock palette lives in NWN's data
      files, not here - so most of these are defined with nothing but an id, and
      the run counts them for the author rather than the converter coining names
      out of a palette it cannot read. NAMES is where the author answers that
      count, and it is applied last, to what is still unnamed;
    * a name typed in the toolset sits on the placed copy rather than on the
      shared blueprint, so the placements are asked for a name first.

    A name two placements disagree about is not the blueprint's, so the definition
    is left unnamed rather than taking one of them: a definition describes a kind,
    and the kind would then depend on which placement was read first.
    """
    names, descriptions, costs, base_items = {}, {}, {}, {}
    for resref in sorted(contents):
        for thing in _placements_in(contents[resref]):
            tpl = str(thing.get("TemplateResRef") or "").strip().lower()
            if not tpl:
                continue
            name = _authored(thing.get("LocalizedName"), thing.get("Tag"))
            if name:
                names.setdefault(tpl, set()).add(name)
            description = str(thing.get("Description") or "").strip()
            if description:
                descriptions.setdefault(tpl, set()).add(description)
            cost = thing.get("cost")
            if isinstance(cost, int) and not isinstance(cost, bool):
                costs.setdefault(tpl, set()).add(cost)
            base_item = thing.get("base_item")
            if isinstance(base_item, int) and not isinstance(base_item, bool):
                base_items.setdefault(tpl, set()).add(base_item)

    def agreed(pool, resref, two_ways="blueprints_named_two_ways"):
        """The one word the placements of a blueprint agree on, or "".

        One placement renaming a shared blueprint is the placement's business,
        and the items side has no field to keep a placement's own words in yet
        (ModuleSchemas.md §7 q3), so a word two placements disagree about is
        dropped rather than picked - a definition describes a kind, and the kind
        would otherwise depend on which placement was read first.
        """
        values = pool.get(resref)
        if not values:
            return ""
        if len(values) > 1:
            report[two_ways].add(resref)
            return ""
        return next(iter(values))

    definitions, by_resref = {}, {}

    def define(identifier, name="", description="", container=False, plot=False,
               takeable=False, cost=None, base_item=None):
        if not identifier:
            return
        record = definitions.setdefault(identifier, {"id": identifier})
        if name and "name" not in record:
            record["name"] = {"default": name}
        if description and "description" not in record:
            record["description"] = {"default": description}
        if container or plot or takeable:
            aspects = record.setdefault("aspects", {})
            # Whether the kind is a player's to pick up at all. The source draws
            # this line by object type - an item blueprint is a thing of the hand,
            # a container or a piece of scenery the area places is a piece of the
            # place - so it is written once on the kind (ItemSchemas.md §4,
            # ModuleSchemas.md §4). A definition defined twice keeps its first
            # answer, which is the blueprint's where a container is also an item.
            if takeable and "takeable" not in aspects:
                aspects["takeable"] = True
                report["takeable_definitions"] += 1
            if container:
                aspects["container"] = {}
            if plot:
                aspects["plot"] = True
        # What the kind is worth, and only for a kind a player may pick up: the
        # economy hangs on that answer (ItemSchemas.md §4). The cost is the
        # source's own `Cost`, the number it writes on every thing it places and
        # on the blueprints it ships; the weight is TENTHS_BY_BASE_ITEM's, by
        # the source's `BaseItem`, because the source states no weight anywhere.
        # A zero is the source's "nothing", and a zero-cost kind is written
        # without a cost rather than with one. A base item the table has no row
        # for is reported rather than guessed at, the rule SLOTS_BY_BASE_ITEM
        # states one table up. Written once per definition, the blueprint's
        # answer where it has one and the placements' where it has none.
        if takeable:
            economy = {}
            if isinstance(cost, int) and not isinstance(cost, bool) and cost > 0:
                economy["cost"] = cost
            if isinstance(base_item, int) and not isinstance(base_item, bool):
                tenths = TENTHS_BY_BASE_ITEM.get(base_item)
                if tenths:
                    economy["weight"] = tenths
                elif tenths is None:
                    report["no_weight_for_the_kind"].add(
                        "%s (base item %s)" % (identifier, base_item))
            if economy and "economy" not in record:
                record["economy"] = economy
                report["economy_carried"] += 1

    for resref in sorted(blueprints):
        blueprint = blueprints[resref]
        identifier = _safe_id(blueprint["tag"] or resref)
        placed_cost = agreed(costs, resref, "costs_two_ways")
        placed_base_item = agreed(base_items, resref, "base_items_two_ways")
        define(identifier,
               name=agreed(names, resref) or _authored(blueprint["name"], blueprint["tag"]),
               description=agreed(descriptions, resref) or blueprint["description"],
               plot=blueprint["plot"],
               takeable=True,
               cost=placed_cost if isinstance(placed_cost, int) else blueprint["cost"],
               base_item=(placed_base_item if isinstance(placed_base_item, int)
                          else blueprint["base_item"]))
        by_resref[resref] = identifier
        report["shipped_blueprints"].add(identifier)

    for resref in sorted(contents):
        for placeable in contents[resref].get("placeables", []):
            if not (placeable.get("container") or placeable.get("contents")):
                continue
            tpl = str(placeable.get("TemplateResRef") or "").strip().lower()
            define(by_resref.get(tpl) or _safe_id(placeable.get("Tag")),
                   name=_authored(placeable.get("LocName"), placeable.get("Tag")),
                   description=str(placeable.get("Description") or "").strip(),
                   container=True)
            # The resref is deliberately NOT indexed here. Two chests of the same
            # stock resref are two definitions - dinnerchest and bathchest are -
            # so a resref would point both placements at whichever was read first,
            # and the second chest's contents would be filed under the first's.
            # _thing_id knows a container by its tag instead.
            report["containers"] += 1

    # Scenery a space holds because the author made something of it and it holds
    # nothing of its own - a door, a tree the author wrote about, the tracks he
    # lets a player follow - since a room offers a thing by what it can answer
    # with (_held_in_a_space). The source ships no blueprint for any of them, so
    # each is defined the way the source's own resref names any unshipped thing,
    # which means the placements of one resref share the definition, as they do
    # for a stock gem, and the words an author wrote on one of them become the
    # kind's.
    held_scenery, described_scenery = set(), {}
    for resref in sorted(contents):
        for kind in ("placeables", "doors"):
            for thing in contents[resref].get(kind, []):
                if not _held_in_a_space(thing):
                    continue
                tpl = str(thing.get("TemplateResRef") or "").strip().lower()
                if not tpl:
                    continue
                if thing.get("container") or thing.get("contents"):
                    continue                  # a holder is defined above, by its tag
                held_scenery.add(tpl)
                said = str(thing.get("Description") or "").strip()
                if said:
                    described_scenery.setdefault(tpl, set()).add(said)

    for tpl in sorted(held_scenery):
        identifier = by_resref.get(tpl) or _safe_id(tpl)
        define(identifier,
               description=agreed(described_scenery, tpl, "described_two_ways"))
        by_resref[tpl] = identifier
        places, areas = _places_of(contents, tpl)
        report["scenery_a_space_holds"].append(
            "%s (%d area(s), %d placement(s))" % (identifier, areas, places))

    # Everything else anything references. Placed last so that a blueprint the
    # module ships, and a container it placed, are already defined and named
    # their own way; what is left is the source's stock palette.
    for resref in sorted(contents):
        for thing in _placements_in(contents[resref]):
            identifier, held = _thing_id(thing, by_resref)
            if held or not identifier:
                continue
            tpl = str(thing.get("TemplateResRef") or "").strip().lower()
            define(identifier,
                   name=agreed(names, tpl),
                   description=agreed(descriptions, tpl),
                   takeable=True,
                   cost=agreed(costs, tpl, "costs_two_ways"),
                   base_item=agreed(base_items, tpl, "base_items_two_ways"))
            if tpl:
                by_resref[tpl] = identifier
            report["stock_blueprints"] += 1

    # What the source says about wearing a thing: its armour bonus, and the place
    # it is worn (ARMOUR_BONUS_PROPERTY, SLOTS_BY_BASE_ITEM). Read off every
    # placement of a blueprint and off the blueprint itself, because which of the
    # two carries it is the module's business rather than the format's - this
    # module's stock ring states its +1 on the instance the area placed, and a
    # .uti the module ships states it on the blueprint whether or not anything
    # places it (nw_it_mring001 is the first and castlekey.uti the second).
    #
    # Written onto the definition, which is where a thing's aspects live, and by
    # the rule the names and the descriptions follow: a definition describes a
    # kind, so placements that disagree about the bonus are left without the
    # aspect and reported rather than taking whichever was read first.
    stated = {}
    for resref in sorted(blueprints):
        equip = _equip_from_the_source(
            blueprints[resref].get("base_item"), blueprints[resref].get("properties"),
            report, by_resref.get(resref) or _safe_id(resref))
        if equip is not None:
            stated.setdefault(resref, set()).add(json.dumps(equip, sort_keys=True))
    for resref in sorted(contents):
        for thing in _placements_in(contents[resref]):
            tpl = str(thing.get("TemplateResRef") or "").strip().lower()
            if not tpl:
                continue
            equip = _equip_from_the_source(
                thing.get("base_item"), thing.get("properties"),
                report, by_resref.get(tpl) or _safe_id(tpl))
            if equip is not None:
                stated.setdefault(tpl, set()).add(json.dumps(equip, sort_keys=True))

    for resref in sorted(stated):
        identifier = by_resref.get(resref)
        definition = definitions.get(identifier) if identifier else None
        if definition is None:
            continue
        if len(stated[resref]) > 1:
            report["equip_two_ways"].add(identifier)
            continue
        definition.setdefault("aspects", {})["equip"] = json.loads(
            next(iter(stated[resref])))
        report["equip_from_the_source"].add(identifier)

    # What the source says a use of the thing does, and says: a potion's Cast
    # Spell property is the whole of its magic (CAST_SPELL_PROPERTY,
    # HEALING_BY_SPELL, SAID_BY_SPELL). Collected the way the armour bonus is -
    # off the blueprint and off every placement, because which of the two
    # carries it is the module's business - and attached to a use below, once
    # the uses are known. Placements that disagree about the spell leave the
    # definition without either and are reported, the same rule the bonus
    # follows.
    casts = {}
    for resref in sorted(blueprints):
        cast = _cast_from_the_source(
            blueprints[resref].get("properties"), report,
            by_resref.get(resref) or _safe_id(resref))
        if cast is not None:
            casts.setdefault(resref, set()).add(json.dumps(cast, sort_keys=True))
    for resref in sorted(contents):
        for thing in _placements_in(contents[resref]):
            tpl = str(thing.get("TemplateResRef") or "").strip().lower()
            if not tpl:
                continue
            cast = _cast_from_the_source(
                thing.get("properties"), report, by_resref.get(tpl) or _safe_id(tpl))
            if cast is not None:
                casts.setdefault(tpl, set()).add(json.dumps(cast, sort_keys=True))

    # What the original offered on each thing besides looking at it, carried as
    # the definition's own uses (_verbs_the_source_offers). Read off the
    # placements, because the boxes are the area object's and a blueprint this
    # module ships carries none of them, and written here rather than at each
    # define() call because a container is defined by its tag and a piece of
    # scenery by its resref: this is the one place both are known (_thing_id).
    #
    # A thing whose placements offer different verbs has no one answer to put in
    # a definition, which describes a kind - the same rule the names and the
    # descriptions follow - so it is defined with none and the run reports it.
    #
    # What a lock on a placed thing asks for. The placement's own `Locked` and
    # `KeyName` are data rather than bytecode, and they are the only word the
    # module has on it: the author's b11chestscript sits on the chest's
    # OnUserDefined, which nothing runs, and its OnUsed is empty. `KeyName` is the
    # *tag* of the key object, so it is resolved against the blueprints the module
    # ships to the id the key's definition has.
    by_tag = {}
    for resref in sorted(blueprints):
        tag = str(blueprints[resref].get("tag") or "").strip()
        if tag and resref in by_resref:
            by_tag.setdefault(tag, by_resref[resref])

    offered, locks, toughness = {}, {}, {}
    for resref in sorted(contents):
        for kind in ("placeables", "doors"):
            for thing in contents[resref].get(kind, []):
                if not _held_in_a_space(thing):
                    continue
                identifier, held = _thing_id(thing, by_resref)
                if not held or identifier not in definitions:
                    continue
                offered.setdefault(identifier, set()).add(
                    tuple(_verbs_the_source_offers(thing, kind)))
                if thing.get("HP") is not None:
                    toughness.setdefault(identifier, set()).add(
                        (thing.get("HP"), thing.get("Hardness")))
                if int(thing.get("Locked") or 0) and str(thing.get("KeyName") or "").strip():
                    locks.setdefault(identifier, set()).add(
                        str(thing.get("KeyName")).strip())

    # What a bash takes off each thing: the hit points and the hardness the area
    # placed it with, read off the placements a space holds - the same gate the
    # verbs are read through - and written on the definition as its
    # `aspects.breakable`.
    #
    # The numbers are the source's and the document states them as they are: an
    # object's hit points are the object's, in the units a bash already works in,
    # and this play has no scale of its own to restate them into - which is what
    # separates them from a creature's, whose source hit points are a party's
    # fight and are restated in the converter's own table (FIGHTS). So there is
    # no `as_written` here: there is nothing to keep beside them.
    #
    # A definition describes a kind, so placements that disagree about how hard
    # the thing is have no one answer to put there: the definition states nothing
    # and the run reports them, the same rule the verbs and the names follow. A
    # thing whose hardness is not stated is written with hit points alone - the
    # damage is then not blunted first - and a thing stating neither is written
    # with no block at all. `Plot` needs no field: a thing that may not be bashed
    # has no bash among its verbs, which is where the source's own box is read
    # (_toolset_boxes).
    for identifier in sorted(toughness):
        stated = toughness[identifier]
        if len(stated) > 1:
            report["breakable_two_ways"].add(identifier)
            continue
        hit_points, hardness = next(iter(stated))
        breakable = {"hp": int(hit_points)}
        if hardness is not None:
            breakable["hardness"] = int(hardness)
        definitions[identifier].setdefault("aspects", {})["breakable"] = breakable
        report["breakable_from_the_source"].add(identifier)

    for identifier in sorted(offered):
        agreed_on = offered[identifier]
        if len(agreed_on) > 1:
            report["verbs_two_ways"].add(identifier)
            continue
        verbs = list(next(iter(agreed_on)))
        # A box this tool reads as the thing's own words is not carried as a
        # verb: those words are the definition's description instead
        # (READ_AS_WORDS, _words_from_the_table), and the run names the box it
        # left behind. A box with no words to put in its place is carried as it
        # was - the tool only reads a box it has something to say about, which
        # is the same rule WORDS follows everywhere else.
        read_as_words = READ_AS_WORDS.get(identifier)
        if read_as_words in verbs and WORDS.get(identifier, {}).get(read_as_words):
            verbs.remove(read_as_words)
        if verbs:
            uses = [{"id": verb} for verb in verbs]
            key = _the_key_a_lock_asks_for(locks.get(identifier), by_tag, identifier, report)
            if key:
                for use in uses:
                    if use["id"] == "open":
                        use["requires"] = {"carries": key}
            definitions[identifier]["uses"] = uses
            report["verbs_from_the_source"] += 1

    # The verb the kind of thing a definition is carries, where no box does
    # (VERBS_BY_KIND): a potion the source put in a chest is drunk, its resref
    # naming the kind and the module shipping no blueprint to say so. Read here,
    # where every definition and every resref are both known, and beside the
    # boxes above so that a potion an area placed carries both.
    for resref in sorted(by_resref):
        use = _use_from_the_kind(resref)
        definition = definitions.get(by_resref[resref])
        if use is None or definition is None:
            continue
        stated = definition.setdefault("uses", [])
        if any(str(existing.get("id")) == use["id"] for existing in stated):
            continue
        stated.append(dict(use))
        report["verbs_from_the_kind"] += 1

    # What a use of the thing does, and says, now that its uses are known: they
    # go on the use they belong to rather than standing beside them, because a
    # use is a verb with its own effect and one definition may carry several
    # (ItemSchemas.md §8). The source states one spell per thing, so it is the
    # drink the kind's own palette named where there is one, or a definition's
    # only use where there is one, and a definition with no single use to put
    # them on is named in the run rather than guessed at. The words are the
    # use's success message, so a player meets them when the use comes off and
    # not before: what a potion is stays its name and description, which this
    # tool does not write from a spell.
    for resref in sorted(casts):
        identifier = by_resref.get(resref)
        definition = definitions.get(identifier) if identifier else None
        if definition is None:
            continue
        if len(casts[resref]) > 1:
            report["casts_two_ways"].add(identifier)
            continue
        cast = json.loads(next(iter(casts[resref])))
        uses = definition.get("uses") or []
        target = None
        for use in uses:
            if str(use.get("id")) == "drink":
                target = use
                break
        if target is None and len(uses) == 1:
            target = uses[0]
        if target is None:
            report["casts_with_no_use"].add(identifier)
            continue
        if cast.get("effect") is not None:
            target["effect"] = cast["effect"]
            report["healing_carried"].add(identifier)
        if cast.get("success"):
            described = target.get("description")
            if not isinstance(described, dict):
                described = {}
            described["success"] = {"default": cast["success"]}
            target["description"] = described
            report["words_carried"].add(identifier)
        if cast.get("look") and not definition.get("description"):
            # The thing's own words, and only where the author wrote none: what
            # a potion looks like, never what it does, so the drinking is where
            # a player learns the effect (LOOK_BY_SPELL).
            definition["description"] = {"default": cast["look"]}
            report["looks_carried"].add(identifier)

    # The words the script behind a use would have said, where the scene says
    # them plainly enough that this tool can (WORDS). Most uses have none.
    _words_from_the_table(definitions, report)

    report["definitions_without_a_name"] = sum(
        1 for record in definitions.values() if "name" not in record)
    # What the game can offer a player to look at: a definition with words of its
    # own is a thing a room will offer an Examine for, and one with nothing
    # behind it stays prose (ScriptsAndState.md §5). Kept as ids, so that the
    # count survives the pruning that leaves out what nothing reaches.
    report["definitions_with_a_description"] = {
        record["id"] for record in definitions.values() if record.get("description")}
    _name_from_the_table(definitions, report, "named_from_the_table")
    report["definitions_still_unnamed"] = sorted(
        record["id"] for record in definitions.values() if "name" not in record)
    return list(definitions.values()), by_resref


def _creature_catalogue(blueprints, placed, dialogues, report,
                        placed_numbers=None, hostiles=frozenset()):
    """The module's creature definitions, as the creatures subschema states one.

    Returns (definitions, by_resref), the second mapping a blueprint's resref to
    the id of the definition it is, so that a placement can be written as a
    reference to it.

    The counterpart of _catalogue and it takes the same thing. A .utc the module
    ships is a definition when something reaches it - an area places it, or the
    document names it: guard001 is Sebastian, authored, with his name and his
    conversation, and no area places him; a script is supposed to, and a script
    is bytecode a document cannot read, so the conversation names the area and
    the converter brings him in with a SpawnPerson there. A shipped .utc
    nothing places and nothing names is left out
    (_prune_to_what_is_named).

    A stock blueprint anything places is defined too, and the document is
    self-contained because of it: a reference out of the file would be a
    reference into somebody else's catalogue, and NWN's palette is not here to
    read. Its id is the source's resref, and its record carries nothing else -
    a stock blueprint's own name lives in NWN's data files, and the name an area
    gave this creature is the placement's, which is where it stays.

    Only the blueprint's own words are read. What an area says about a creature it
    placed - the name the author typed over the blueprint's, the dialogue the
    placement carries - is the placement's, and is written on the occupant: see
    _person.

    A person the module means a player to fight carries a `fight` block as well:
    the play's own capability scores, restated from the source's abilities
    (_restated_caps), and the play's hit points, which no bridge between the two
    games can carry (FIGHTS). `placed_numbers` is what the areas said about the
    creatures they placed and `hostiles` the resrefs they placed in a faction
    that means a fight (_placed_creature_numbers); a placement wins over the
    blueprint where both carry a number, because the placement is what the author
    set. The source's own numbers ride beside the play's in `as_written`, since
    the restatement is this tool's and a reader comparing the two files has the
    one the other was made from.
    """
    placed_numbers = placed_numbers or {}
    definitions, by_resref = {}, {}
    for resref in sorted(blueprints):
        blueprint = blueprints[resref]
        # What the blueprint itself hangs on its creature, read here as well as
        # on every placement of it: a person the module ships and never places
        # has no placement for the run to read, and a script on a blueprint is
        # as unread as one on an area object (CREATURE_SCRIPTS).
        _the_creature_scripts_not_read(_creature_events(blueprint),
                                       dialogues, report)
        identifier = _safe_id(blueprint["tag"] or resref)
        if not identifier:
            continue
        record = {"id": identifier}
        name = str(blueprint.get("first_name") or "").strip()
        if name:
            record["name"] = {"default": name}
        description = str(blueprint.get("description") or "").strip()
        if description:
            record["description"] = {"default": description}
        #A dialogue the module does not hold is no dialogue: the field is kept
        #only where it names one of the conversations the document carries.
        conversation = str(blueprint.get("conversation") or "").strip()
        if conversation and conversation in dialogues:
            record["conversation"] = conversation
        definitions.setdefault(identifier, record)
        by_resref.setdefault(resref, identifier)
        report["shipped_creatures"].add(identifier)

    for resref in sorted(placed):
        if resref in by_resref:
            continue
        identifier = _safe_id(resref)
        if not identifier:
            continue
        definitions.setdefault(identifier, {"id": identifier})
        by_resref.setdefault(resref, identifier)
        report["stock_creatures"] += 1

    # What the module means a player to fight, written onto the definitions of
    # the creatures it placed that way.
    by_id = {record["id"]: record for record in definitions.values()}
    for resref in sorted(hostiles):
        identifier = by_resref.get(resref)
        if identifier is None or resref not in FIGHTS:
            continue
        numbers = dict(placed_numbers.get(resref, {}))
        blueprint = blueprints.get(resref, {})
        for key, value in (blueprint.get("numbers") or {}).items():
            numbers.setdefault(key, value)
        by_id[identifier]["fight"] = _fight_block(numbers, FIGHTS[resref], resref)
        report["fight_numbers_written"].add(resref)

    report["creature_definitions_without_a_name"] = sum(
        1 for record in definitions.values() if "name" not in record)
    _name_from_the_table(definitions, report, "creatures_named_from_the_table")
    report["creature_definitions_still_unnamed"] = sorted(
        record["id"] for record in definitions.values() if "name" not in record)
    return list(definitions.values()), by_resref


# Which of the play's capabilities each of the source's six abilities is.
#
# This is the play's own bridge read the other way round: D20_Converter
# .ability_match says which source ability each play capability comes from (ST
# from STR, RE and ME from INT, and so on), and _restated_caps is that table
# run backwards to write a module the bridge will read as the source intended.
# One source ability becomes one play capability rather than the average of a
# group, because the play reads each capability's own percentile and the source
# wrote one number for the whole group.
CREATURE_ABILITIES = {
    "ST": "Str", "CO": "Con",
    "RE": "Int", "ME": "Int",
    "IN": "Wis", "EM": "Wis",
    "AG": "Dex", "MD": "Dex", "QU": "Dex",
    "CH": "Cha", "PR": "Cha", "MX": "Cha", "SD": "Cha",
}


# The play's numbers for a person the module means a player to fight, keyed by
# the resref of the creature it placed - the way NAMES is keyed by a definition's
# id and CONVERSATION_SCRIPTS by a script's name.
#
# Which person is hostile is read out of the module rather than listed here
# (_hostile_factions), and how hard they are to hit and how well they hit is
# restated from the abilities the module wrote them with (_restated_caps), so the
# only number this table holds is the one no bridge between the two games could
# derive: the play's hit points. The source's are a party's fight - Prospero's
# 288 are a level-48 encounter - while the play's own sheet is worth about forty,
# so what a fight takes off him is the author's number, and the reason it is that
# number is written beside it. A hostile creature with no entry here is given no
# `fight` and named in the run, which is where the next number goes.
#
#   "hp"        the play's hit points for them: what a fight takes off them.
#   "yields_at" optional: the hit points at which they give up instead of being
#               beaten to none, which is the source's own ending for this
#               module's boss (his author's script surrendered him when he was
#               nearly dead).
FIGHTS = {
    # Prospero, in the Abode, the module's one hostile placement (faction
    # "Prospero", a child of "Hostile"). Eighteen is a boss of a fight: half
    # again the demo opponent's twelve, some sixteen exchanges with the numbers
    # below, and a fight a player can lose. He gives up at his last hit point,
    # which is where the author's own script ended it.
    "nw_commale": {"hp": 18, "yields_at": 1},
}


# The play's capability score for an ability the source wrote as a d20 number.
#
# The play's bridge runs one way: a percentile capability is read as a d20
# modifier (ConflictManagerD20.percentile_to_d20_mod - FUNC_1 to a 1-20 score,
# then the usual (score - 10) / 2). This is that chain inverted so that the
# number written here is the number the play reads back: 45 + 10 x modifier,
# which FUNC_1 takes to exactly 10 + 2 x modifier, and which (score - 10) / 2
# reads as the modifier the source's own ability gives. A source ability of 15 is
# its +2, and 65 is the percentile that reads as +2; 20 is +5, and 95.
def _restated_cap(ability):
    return 45 + 10 * ((int(ability) - 10) // 2)


def _restated_caps(numbers):
    """The play's thirteen capabilities, restated from a creature's abilities."""
    return {cap: _restated_cap(numbers.get(ability, 10))
            for cap, ability in CREATURE_ABILITIES.items()}


def _fight_block(numbers, fight, resref):
    """A `fight` block: the play's numbers, with the source's kept beside them.

    `as_written` is not read by the game - ModuleDocument.gd's _validate_fight
    tolerates it and reads nothing out of it - and holds what the source said, so
    that the restatement can be checked against the file it came from.
    """
    block = {
        "caps": _restated_caps(numbers),
        "hp": int(fight["hp"]),
    }
    if fight.get("yields_at"):
        block["yields_at"] = int(fight["yields_at"])
    as_written = {}
    if "HitPoints" in numbers:
        as_written["hit_points"] = int(numbers["HitPoints"])
    if "ChallengeRating" in numbers:
        as_written["challenge_rating"] = numbers["ChallengeRating"]
    abilities = {key: numbers[key] for key in ("Str", "Dex", "Con", "Int", "Wis", "Cha")
                 if key in numbers}
    if abilities:
        as_written["abilities"] = abilities
    if as_written:
        block["as_written"] = as_written
    return block


def _hostile_factions(factions):
    """The module's factions that mean a fight: "Hostile" and its children.

    Read from the module's own table rather than assumed from an ID, because the
    IDs are the module's own numbering: this module's boss stands in faction 10,
    which is a fight only because 10's parent is the faction the table names
    "Hostile".
    """
    named = {index for index, entry in factions.items()
             if entry["name"].lower() == HOSTILE_FACTION_NAME.lower()}
    reachable = set(named)
    for index in factions:
        at, seen = index, set()
        while at is not None and at not in seen:
            if at in named:
                reachable.add(index)
                break
            seen.add(at)
            at = factions.get(at, {}).get("parent")
    return reachable


def _placed_creature_numbers(contents, hostiles, report):
    """What the areas say about the creatures they place, keyed by resref.

    Returns {resref: {field: value}} of the numbers the placements carry, which
    _creature_catalogue reads as a creature's own where the blueprint says
    nothing. The placements are merged rather than kept apart because a
    definition is shared by every placement of it, so one set of numbers has to
    stand for all of them; two placements that disagree are named in the run, the
    first one read being what the document carries.

    Which resrefs were placed in a faction that means a fight is returned beside
    them, as a set: a person is hostile because an area put them there.
    """
    numbers, placed_hostile, first = {}, set(), {}
    for resref in sorted(contents):
        for creature in contents[resref].get("creatures", []):
            tpl = str(creature.get("TemplateResRef") or "").strip().lower()
            if not tpl:
                continue
            carried = {key: creature[key] for key in CREATURE_NUMBERS
                       if key in creature}
            if int(carried.get("FactionID", -1)) in hostiles:
                placed_hostile.add(tpl)
            known = numbers.setdefault(tpl, {})
            for key, value in carried.items():
                if key not in known:
                    known[key] = value
                    first[(tpl, key)] = resref
                elif known[key] != value:
                    report["creatures_placed_two_ways"].add(
                        "%s: %s is %s in %s and %s in %s" %
                        (tpl, key, known[key], first[(tpl, key)], value, resref))
    return numbers, placed_hostile


def _conversation_of(creature, dialogues, blueprints=None):
    """The dialogue a placed creature carries, or "" for none.

    NWN puts it in `Conversation`, leaving ScriptDialogue at the engine default
    (nw_c2_default4). The tutorial areas are the exception: they name the
    dialogue in ScriptDialogue and leave Conversation empty. Take whichever one
    names a dialogue this module actually holds.

    An area's creature list holds what the author changed, not what the creature
    came with, so one that names no dialogue of its own is looked up in the
    blueprint it instantiates before being counted as having nothing to say.
    """
    for key in ("Conversation", "ScriptDialogue"):
        name = creature.get(key, "")
        if name and name in dialogues:
            return name
    if blueprints:
        tpl = str(creature.get("TemplateResRef") or "").strip().lower()
        name = str(blueprints.get(tpl, {}).get("conversation") or "").strip()
        if name in dialogues:
            return name
    return ""


def _object_conversation(obj, dialogues):
    """The dialogue a placeable or a door carries, or "" for none.

    The field is the same one a creature uses, and it is read the same way: it
    counts only where it names a dialogue this module holds, so the castle's
    torch brackets pointing at `untitled000` - a dialogue this module does not
    ship - say nothing here rather than opening on nothing.
    """
    name = str(obj.get("Conversation") or "").strip()
    return name if name in dialogues else ""


def _starts_its_conversation(obj):
    """Whether a script on the thing is what starts the conversation it carries.

    A thing's Conversation field is only the .dlg that ActionStartConversation
    plays - it does not play itself. The toolset leaves a door's transition and a
    placeable's use to their scripts, so a door with no OnFailToOpen or OnClick,
    and a placeable with no OnUsed, is one whose line the original never spoke,
    however the field is filled in. (The toolset's own way of wiring a placeable
    is the stock `nw_g0_convplac` in its OnUsed, which plays the field, and its
    `Useable` box is what puts a use on the radial at all; this module's tree has
    neither.) Such a dialogue is not offered as something to do in the area; it is
    left to the conversations nothing carries, which is where the text of a line
    no player can reach is kept. The door out of Sebastian's camp and the fruit
    tree in the scrub are the two things in this module that carry a dialogue and
    start it nowhere, which is why a dialogue a thing carries can end up here
    beside the ones no thing carries at all.
    """
    return any(obj.get(event) for event in STARTER_EVENTS)


def _object_label(obj, dialogue):
    """What to call the thing a conversation hangs on, for the option that
    offers it.

    An author's own name for the thing is used where there is one; a door is
    usually named by its tag (D10ToBeach), which is a handle rather than a name,
    so those are left to the line the conversation opens with - the same rule the
    conversations no one carries are listed by.
    """
    name = str(obj.get("LocName") or "").strip()
    tag = str(obj.get("Tag") or "").strip()
    if name and name.lower() != tag.lower():
        return "Look at %s" % _inline(name)
    return _opening_line(dialogue)


def _as_this_play_says_it(text, report):
    """A line of the source's as this play says it: the author's own words, with
    what is about the machine the original ran on, his own slips of the pen, and
    a break his editor left in the middle of a sentence taken out.

    The one place a line of the source's is mended, so an entry's words and a
    reply's label are the same words by the same rules. A space's own text is not
    passed through here: that text is this tool's, written for the play it is
    written in.
    """
    out = _without_keys_the_play_has_not(text, report)
    out = _without_the_typos_the_author_left(out, report)
    return _without_a_break_inside_a_sentence(out, report)


def _without_keys_the_play_has_not(text, report):
    """The line with the source's key-hints taken out.

    Only the sentences written out in KEYS_THE_PLAY_HAS_NOT go, so a line of the
    author's own that happens to use the word stands. The drop closes the gap it
    leaves and keeps the line breaks the line had, since a line may be several.
    """
    out = str(text)
    for sentence in KEYS_THE_PLAY_HAS_NOT:
        if sentence not in out:
            continue
        report["key_hints_dropped"] += 1
        out = "\n".join(
            re.sub(r"[ \t]+", " ", line).strip()
            for line in out.replace(sentence, "").split("\n"))
    return out


def _without_the_typos_the_author_left(text, report):
    """The line with the source's own slips of the pen mended (TYPOS_MENDED).

    A slip written as the whole of a line is mended only where the line is
    nothing else: the same words open a line the author got right, and that line
    is his. Every other slip is mended wherever it falls, since the wrong words
    are the author's own and no phrase the module uses for anything.
    """
    out = str(text)
    for wrong, right, whole in TYPOS_MENDED:
        if whole and out.strip() != wrong:
            continue
        if not whole and wrong not in out:
            continue
        report["typos_mended"] += 1
        out = right if whole else out.replace(wrong, right)
    return out


def _without_a_break_inside_a_sentence(text, report):
    """The line with the source's own mid-line breaks closed.

    The original's dialogue box wrapped a long line itself, so a break the author
    left where no sentence ends is where his editor's window ended and not a line
    he chose: this play wraps the line too, and reads it as one. A break after a
    sentence ends stands, since a line may be several.
    """
    lines = str(text).split("\n")
    kept = [lines[0]]
    for line in lines[1:]:
        before = kept[-1].rstrip()
        if line.strip() and before and before[-1] not in SENTENCE_ENDS:
            report["breaks_closed"] += 1
            kept[-1] = before + " " + line.lstrip()
        else:
            kept.append(line)
    return "\n".join(kept)


def _conversation_definition(dialogue, resref, report, leaving=None):
    """One dialogue as a conversation the document holds: its entries, each with
    its replies.

    The definition's id is the dialogue's own resref. An entry's id is `eNN`, NN
    being where the entry stands in the original's list: the id is the
    conversation's own - unique among its entries and carrying no part of the
    resref, which the game joins to it when it builds the space an entry is played
    as (`<resref>_eNN`). An entry is not a space: its id only has to be unique in
    its conversation, and the name it makes with the resref may not be a space's.

    A reply leads to an entry of the same conversation, or nowhere. The original
    ended a conversation by having a reply with no follow-up entry - the engine
    closed the dialogue and ran the DLG's EndConversation script, saying nothing
    - and a reply with no goto is that ending: the game returns the player to the
    space the talk was entered from, which only the game knows. Making the end a
    record of its own would say "The conversation ends." in the way of the text
    behind it and cost a press: the reply that leads nowhere is already a way
    out, and it reads as one ("Farewell.", "Say nothing more.").

    What the conversation's scripts did is carried on the entry they ran on
    (CONVERSATION_SCRIPTS): an entry whose script set a flag takes the SetFlag
    action, an entry a leaving script takes the person out of takes the
    MovePerson action, and an entry a reply's own line takes them out of takes
    it too, that entry being the one the reply leads on to. A line that killed
    the person rather than walking them off takes KillPerson, which is what the
    ending's own MovePerson would otherwise have said on that one entry, and a
    line that wounded the player takes DamagePlayer for what it took. A line a
    script sends somebody from takes a MovePerson of its own for where they
    went, after whatever else the line did: an entry states a list of actions
    and not one, so a line that sets a flag and sends somebody off says both, in
    the order the script did them (p1d0seb_telenpc).
    A script read as showing something - a fight the original played out in the
    world, somebody walking off - gets an entry of its own between the reply and
    where that reply leads, since what a player saw is not an effect a document
    can run: the words are this tool's and the module's notes say so.

    An entry whose whole line is an instruction for the machine the original ran
    on is not written at all, and the links that led to it are closed over it
    (LINES_THE_PLAY_HAS_NOT): the entry a link lands on is the first after the run
    of them that stands, or the link leads nowhere and the talk ends where the run
    does. A line that leaves the player a choice of ways on is left standing and
    named in the report, since closing over it would follow one branch and lose the
    other. A conversation left with no entries at all returns None, and the caller
    takes it out of the document.

    Where the play has a lesson of its own to teach at one of these lines
    (LESSONS_THE_PLAY_TEACHES), its entries are written here, each leading to the
    next and the last to what the line's reply led to, so the lesson stands where a
    narration entry does. Those words are this tool's writing, as a narration
    entry's are, and the module's notes and the run both say so.

    `leaving` is the id of the person who carries the conversation, where one
    does: it is whose leaving script moves them, and a conversation a thing
    carries has none - nothing in the document moves a thing yet. A conversation
    the module leaves by a script nothing carries is the one other way a person
    is taken away, and the reading names both the conversation and the person
    (LEAVING_CONVERSATIONS).
    """
    def entry_id(i):
        return "e%02d" % i

    # The entries this play has not (LINES_THE_PLAY_HAS_NOT): a whole line of the
    # author's that is an instruction for the machine the original ran on, and says
    # nothing else. The line goes and every link that led to it is closed over it:
    # followed through the run of them to the first entry that stands, or to
    # nowhere, which is where the run ends and the talk with it.
    gone = set(LINES_THE_PLAY_HAS_NOT.get(resref, set()))

    def the_entry_a_link_lands_on(target):
        """Where a link that led to `target` lands once the play's absent entries
        are gone: the first entry at or after it that stands, or None where the run
        of them reaches the end of the dialogue and the talk ends there.

        Followed forwards only, since a line's way on is a later line: a link that
        led back to an earlier entry the play has not was written to lead there,
        and the run it lands in is the one from where the link points.
        """
        while target in gone:
            target += 1
            if target >= len(dialogue["entries"]):
                return None
        return target

    def the_ways_on(at):
        """The entries the lines at `at` lead to, each counted once and in the
        order the replies of it offer them, once the play's absent entries are
        closed over. Where the run of them is followed to nowhere the way on is
        not one, and it is left out: the reply that offered it ends the talk.
        """
        if not 0 <= at < len(dialogue["entries"]):
            return []
        ways = []
        for reply_index in dialogue["entries"][at]["replies"]:
            for target in dialogue["replies"][reply_index]["targets"]:
                if not 0 <= target < len(dialogue["entries"]):
                    continue
                landet = the_entry_a_link_lands_on(target)
                if landet is not None and landet not in ways:
                    ways.append(landet)
        return ways

    # A line the play has not whose own line leaves the player a choice is left
    # standing, and the run names it: closing over it would mean following one of
    # its branches and losing the other, which is not this tool's to choose. The
    # author's line then stands and is read as any line of his is.
    for at in sorted(gone):
        if not 0 <= at < len(dialogue["entries"]):
            report["lines_the_play_has_not_refused"].append(
                "%s_%s (no such entry in the dialogue)" % (resref, entry_id(at)))
            gone.discard(at)
        elif len(the_ways_on(at)) > 1:
            report["lines_the_play_has_not_refused"].append(
                "%s_%s (the line leaves a choice of %d ways on)" % (
                    resref, entry_id(at), len(the_ways_on(at))))
            gone.discard(at)

    # What a reply's own script shows, and the entry that shows it. A script read
    # as "shows" (CONVERSATION_SCRIPTS) is one whose whole effect a player watched
    # happen in the world and the original never wrote down, so its words are this
    # tool's; the entry is put between the reply and where the reply leads, with
    # one way on, so the play sees what happened before it hears the answer. One
    # entry per script rather than per reply: the script is what happened, and the
    # conversation offers it on more than one line only because several lines are
    # answers to the same thing.
    showing, showing_ids, narration = {}, set(), []

    def the_showing_entry(reply, onward):
        """The entry that shows what this reply's own script did, or `onward`.

        Made once per script and the place it leads: one script offered on three
        lines is one thing that happened, so the three lines share the entry that
        says it - and a script that leads on in two places (a reply with two
        targets) gets the entry it needs for each, since where an entry goes is
        its own. `onward` is None where the reply leads nowhere, and the
        narration entry's own Continue reply then leads nowhere either, so the
        talk ends after what the player saw - or names the room the play is left
        in, where the table says the play went along with whoever was walked
        (`moves["the_play_comes_along"]`, the kelp shore below).
        """
        script = str(reply.get("script") or "").strip()
        reading = _script_of_the_table(script)
        told = str(reading.get("shows") or "").strip()
        if not told:
            return onward
        if (script, onward) in showing:
            return showing[(script, onward)]
        # The id is the conversation's own, and it is named for the script rather
        # than numbered so that a re-run of this tool names the same entry again
        # however the dialogue's lines moved. The resref it is played under is the
        # game's to join on.
        identifier = "shows_%s" % script
        n = 2
        while identifier in showing_ids:
            identifier, n = "shows_%s_%d" % (script, n), n + 1
        showing_ids.add(identifier)
        showing[(script, onward)] = identifier
        sent = _who_a_script_sends(script)
        answer = {"label": CONTINUE_LABEL}
        if onward:
            answer["goto"] = onward
        elif sent and sent[0]["the_play_comes_along"]:
            # Where the play is left when the source walks somebody it was
            # watching go and the line the player chose by says they go too
            # ("(Go back to the boat with Trinculo)"). A choice carries the player
            # by naming a space, wherever in the module it is, so the way on
            # names the room the person below is sent to: the play and the one it
            # followed land together and cannot come apart (Game.change_node
            # travels the play to a space of another location). A reply that leads
            # on has its own way on and keeps it, the play then following the talk
            # rather than the walk - the two are not both true in this module.
            answer["goto"] = str(sent[0]["to"][2])
        record = {"id": identifier, "text": told, "options": [answer], "actions": []}
        # A script can send somebody somewhere as well as be watched doing it -
        # the kelp shore's three walks are both, and it is the walk that leaves
        # the room (see the table). Written on the narration and not on the reply
        # because what the player watched happen and where it left them are one
        # moment: the narration is the space that carries the words, and the
        # reply it leads to is only the talking.
        #
        # The record is shared by every reply that offers this script, so the
        # move is written once however many lines lead through it - which is
        # right, since one script run one way moves one person once.
        for walk in sent:
            _add_a_move(record, walk)
            told_where = walk["to"][1] if len(walk["to"]) > 1 else "nowhere"
            report["people_sent_by_script"].add("%s to %s (from %s)" % (
                walk["person"], told_where, script))
            if walk["the_play_comes_along"] and not onward:
                # Named apart from the move above, because the move is the
                # source's and this is the tool's reading of the line that chose
                # it (see the table): a reader of the run can tell the two apart.
                report["walks_the_play_goes_with"].add("%s to %s (from %s)" % (
                    walk["person"], told_where, script))
        narration.append(record)
        report["shown_from_the_table"].add(script)
        return identifier

    def the_flag_an_entry_sets(entry):
        """The flag this entry's own script sets, as [name, value] or []."""
        told = _script_of_the_table(entry.get("script")).get("sets")
        return [told["flag"], str(told["is"])] if told else []

    def the_wound_an_entry_deals(entry):
        """The hit points this entry's own script takes off the player, or 0.

        A wound nothing can carry is no wound: the source's damage is a number
        and a type, and a document's DamagePlayer is the number alone, so a
        script read as "wounds" gives its entry that action with what it took.
        """
        told = _script_of_the_table(entry.get("script")).get("wounds")
        return int(told) if told else 0

    def the_person_the_end_takes(ways_out, where):
        """The person the end of the conversation takes out of the module, and
        the script that says so, as (id, said) - or ("", "") where this entry
        is not one it ends in, or where no script says anybody leaves.

        The engine runs the DLG's EndConversation when the dialogue closes,
        which in a document is the entry every reply of which leads nowhere: a
        reply with no further entry, or an entry with no replies at all.
        `ways_out` says, per reply, whether it ends the talk. Where an entry can
        end the conversation but need not - one of two replies leads on - the
        effect has no home, and the run says so rather than moving a person the
        player may still be speaking to.

        Two things may say it: the end script, where the conversation names one
        (CONVERSATION_SCRIPTS), and this tool's reading of the module's own
        escape scripts for the person where the conversation names none and
        nothing carries them (LEAVING_CONVERSATIONS).
        """
        if not leaving:
            return ("", "")
        by_its_script = [name for name in dialogue.get("end_scripts") or []
                         if _script_of_the_table(name).get("ends_with") == "leave"]
        by_the_reading = LEAVING_CONVERSATIONS.get(str(dialogue.get("resref")), "") == leaving
        if not by_its_script and not by_the_reading:
            return ("", "")
        if all(ways_out):
            return (leaving, " and ".join(by_its_script))
        if any(ways_out):
            # An entry with a choice, one way out of which is out of the
            # conversation: it may end here or go on, so where the leaving
            # script belongs is not for this tool to decide.
            report["end_effects_with_nowhere_to_go"].append(where)
        return ("", "")

    # The lesson this play teaches where the source taught the original's machine
    # (LESSONS_THE_PLAY_TEACHES): the entries written out here, each leading to the
    # next and the last to what the line's reply led to, so the lesson stands
    # between what the player chose and what answers them - which is where a
    # narration entry goes, and for the same reason. The words are this tool's and
    # not the author's: the module's own notes say so and the run names every one.
    lessons = {}
    for at, told in sorted(LESSONS_THE_PLAY_TEACHES.get(resref, {}).items()):
        ways = the_ways_on(at)
        if at in gone or len(ways) != 1:
            # A lesson has to stand on the way from one line to the next: two ways
            # on would have it stand on both, or on neither, and the tool does not
            # choose which. Named as the game plays it, so a reader finds it.
            report["lessons_nowhere_to_stand"].append("%s_%s (with %d ways on)" % (
                resref, entry_id(at), len(ways)))
            continue
        if any(_script_of_the_table(dialogue["replies"][r].get("script")).get("shows")
               for r in dialogue["entries"][at]["replies"]):
            # A narration entry already stands between that reply and where it
            # leads, and the lesson would take its place: what the player watched
            # happen is not the tool's to drop, so the lesson is not written.
            report["lessons_nowhere_to_stand"].append(
                "%s_%s (the reply shows something)" % (resref, entry_id(at)))
            continue
        onward = entry_id(ways[0])
        writing = []
        for n, (identifier, words) in enumerate(told):
            answer = {"label": CONTINUE_LABEL,
                      "goto": told[n + 1][0] if n + 1 < len(told) else onward}
            writing.append({"id": identifier, "text": words, "options": [answer],
                            "actions": []})
        lessons[at] = writing
        for identifier, words in told:
            report["lessons_the_play_teaches"].append("%s in %s, before %s: %s" % (
                identifier, resref, onward, words))

    entries = []
    reached = set()
    for i, entry in enumerate(dialogue["entries"]):
        if i in gone:
            # The whole line is the source's instruction for the machine it ran on,
            # and the play has neither that machine nor the keys: the entry is not
            # written, and every link that led to it lands past it (above). The
            # words are named in the run as the author wrote them, so a reader can
            # find the line again in the .mod and in the source walk.
            report["lines_the_play_has_not"].append("%s_%s: %s" % (
                resref, entry_id(i), " ".join(str(entry["text"]).split())))
            continue
        text = _as_this_play_says_it(entry["text"], report)
        if not text:
            report["empty_entry_texts"] += 1
            text = EMPTY_LINE_TEXT
        options, ways_out = [], []
        if entry["replies"]:
            offered_guards = _the_guards_beside(entry, "reply_guards", len(entry["replies"]))
            for at, reply_index in enumerate(entry["replies"]):
                reply = dialogue["replies"][reply_index]
                label = (_as_this_play_says_it(reply["text"], report)
                         or CONTINUE_LABEL)
                if not reply["text"]:
                    report["empty_reply_labels"] += 1
                # What the link from this line to this reply asks, and what the
                # link from the reply to the entry it leads to asks: the engine
                # runs both, so the option asks both.
                offered = offered_guards[at]
                target_guards = _the_guards_beside(reply, "target_guards",
                                                   len(reply["targets"]))
                ways = [(landet, g) for landet, g in
                        ((the_entry_a_link_lands_on(t), g)
                         for t, g in zip(reply["targets"], target_guards)
                         if 0 <= t < len(dialogue["entries"]))
                        if landet is not None]
                if len(ways) > 1:
                    report["multi_target_replies"] += 1
                where = "%s_%s" % (resref, entry_id(i))
                for n, (target, target_guard) in enumerate(ways):
                    reached.add(target)
                    answer = {"label": label if n == 0 else "%s (%d)" % (label, n + 1)}
                    told = lessons.get(i)
                    shown = the_showing_entry(reply, entry_id(target))
                    if told:
                        # The play's own lesson answers this line's reply, and the
                        # line the reply led to follows it: the lesson stands where
                        # a narration entry would, between what the player chose and
                        # what answers them.
                        answer["goto"] = told[0]["id"]
                    elif shown:
                        answer["goto"] = shown
                    condition = _the_condition_of_links(
                        [offered, target_guard], where, report)
                    if condition:
                        answer["requires"] = condition
                    options.append(answer)
                    ways_out.append(False)
                if not ways:
                    # No follow-up entry is the end of the talk: the game takes
                    # the player back to the space it was entered from, which is
                    # what the engine's closing of the dialogue came to.
                    answer = {"label": label}
                    shown = the_showing_entry(reply, None)
                    if shown:
                        answer["goto"] = shown
                    condition = _the_condition_of_links([offered], where, report)
                    if condition:
                        answer["requires"] = condition
                    options.append(answer)
                    ways_out.append(True)
        else:
            options.append({"label": "Say nothing more."})
            ways_out.append(True)
        record = {"id": entry_id(i), "actions": [], "text": text, "options": options}
        # What the conversation's own scripts do, read out of the name of each
        # (CONVERSATION_SCRIPTS). A script that set a flag ran as the line was
        # spoken, and the entry is the line: showing the entry is not an action
        # of its own, so the flag stands alone rather than beside anything - and
        # everything else the line does is an action after it, because a line
        # that sets a flag and sends somebody off is one line doing two things
        # and the list is what says so.
        sets = the_flag_an_entry_sets(entry)
        wound = the_wound_an_entry_deals(entry)
        # A line whose own script kills the person the conversation is with is a
        # death rather than a walk, and the play keeps which of the two it was: so
        # it answers the conversation's own ending, which would have walked them
        # off from here as it does from the other ways this one ends. Where it
        # did, the run says so, since the ending's own script is then not what the
        # document writes on this entry.
        death = leaving if _script_of_the_table(entry.get("script")).get("kills") == "self" else ""
        leaves, said = the_person_the_end_takes(ways_out, record["id"])
        # A line whose own script says it takes the person away is the entry it
        # is spoken on - the NPC's line here, a player's reply's the entry it
        # leads on to, below.
        if not leaves and leaving and \
                _script_of_the_table(entry.get("script")).get("takes") == "leave":
            leaves, said = leaving, str(entry.get("script"))
        if death and leaves:
            report["departures_a_death_replaced"].add("%s in %s (%s)" % (
                death, dialogue.get("resref"), said or "the conversation's ending"))
            leaves, said = "", ""
        if sets:
            record["actions"].append({"action": "SetFlag", "action_params": sets})
            report["flags_from_the_source"].setdefault(sets[0], int(sets[1]))
        if death:
            record["actions"].append({"action": "KillPerson", "action_params": [death]})
            report["people_killed_by_script"].add("%s in %s (%s)" % (
                death, dialogue.get("resref"), entry.get("script")))
        elif wound:
            record["actions"].append(
                {"action": "DamagePlayer", "action_params": [str(wound)]})
            report["people_wounded_by_script"].add("the player in %s (%s)" % (
                dialogue.get("resref"), entry.get("script")))
        elif leaves:
            record["actions"].append(
                {"action": "MovePerson", "action_params": [leaves]})
            # One line per conversation rather than per entry: a leaving script
            # takes the same person out of every ending the conversation has.
            if said:
                report["people_leaving_by_script"].add("%s from %s (%s)" % (
                    leaves, dialogue.get("resref"), said))
            else:
                report["people_leaving_unwired"].add("%s from %s" % (
                    leaves, dialogue.get("resref")))
        # Where this line's own script sends somebody: a move of its own, after
        # whatever else the line did, because it is the one effect that is about
        # a person's place rather than about the line (the flag above and this
        # are the two things p1d0seb_telenpc does).
        for sent in _who_a_script_sends(entry.get("script")):
            _add_a_move(record, sent)
            report["people_sent_by_script"].add("%s to %s (from %s)" % (
                sent["person"], sent["to"][1], entry.get("script")))
        # What this line's own words hand over, where no script does
        # (GIVEN_BY_THE_WORDS): an action of its own after the line has said
        # itself, which is where a move of its own stands too.
        given = GIVEN_BY_THE_WORDS.get(resref, {}).get(i)
        if given:
            record["actions"].append(
                {"action": "GiveThing", "action_params": [str(given)]})
            report["given_by_the_words"].append(
                "%s: %s given on entry e%02d" % (resref, given, i))
        entries.append(record)

    # The entries that show what a reply's script did, after the lines they are
    # reached from: a conversation reads as its own lines first, and what the
    # source showed between two of them comes after. They were made while the
    # replies were built, since a reply is what leads into one.
    entries.extend(narration)
    # The lesson the play teaches, after both: it answers a reply, so it comes
    # after the line that reply was offered on, and after what the player watched
    # happen, since being told about a thing follows seeing it.
    for at in sorted(lessons):
        entries.extend(lessons[at])

    # A line that takes the person away where the conversation's end does not: a
    # reply's own script (CONVERSATION_SCRIPTS, "takes"), which the engine runs as
    # the player's line is taken, so the entry it leads on to - the entry that
    # answers it - is the entry the person is gone by. Only where that reply
    # leads to one entry: a reply that forks takes the person away once and says
    # what follows in two places, and which of them he left on is not this tool's
    # to choose.
    by_id = {record["id"]: record for record in entries}
    read = set()
    for i, entry in enumerate(dialogue["entries"]):
        for reply_index in entry["replies"]:
            if reply_index in read:
                continue                       # one reply, offered on many lines
            read.add(reply_index)
            reply = dialogue["replies"][reply_index]
            if _script_of_the_table(reply.get("script")).get("takes") != "leave" \
                    or not leaving:
                continue
            targets = [t for t in reply["targets"] if 0 <= t < len(dialogue["entries"])]
            if len(targets) != 1:
                # The report names the entry as the game plays it - the resref and
                # the entry's own id together - since that is what a reader can
                # find in the module's spaces.
                report["end_effects_with_nowhere_to_go"].append("%s_%s" % (resref, entry_id(i)))
                continue
            landet = the_entry_a_link_lands_on(targets[0])
            if landet is None:
                # The reply leads into a run of the play's absent entries and out
                # of the dialogue: the person is gone and there is no line for the
                # going to be written on, which the run says rather than moving
                # somebody on an entry the play never reaches.
                report["end_effects_with_nowhere_to_go"].append("%s_%s" % (resref, entry_id(i)))
                continue
            onward = by_id[entry_id(landet)]
            # The move is one action of that entry's own, after whatever the
            # entry already does: the line that answers the player is the line
            # the person is gone by, and it says so however much else it says.
            _add_a_move(onward, {"person": leaving, "to": []})
            report["people_leaving_by_script"].add("%s from %s (%s)" % (
                leaving, dialogue.get("resref"), reply.get("script")))

    report["unreachable_entries"] += sum(
        1 for i in range(len(dialogue["entries"])) if i not in reached and i not in gone)

    # A line that does nothing but say its words states no action at all: the game
    # reads a record stating none as ShowText, which does nothing but show the
    # entry, and its words are the entry's own `text` (ModuleDocument.
    # _build_entry_space). So the list is dropped where it came out empty rather
    # than written as one action saying nothing - a row an author would read as an
    # effect of the line. Done last, because what a line does is added to it in
    # more than one place: the reply that leads to it may move somebody after the
    # line itself was built (the move added below).
    for record in entries:
        if not record.get("actions"):
            record.pop("actions", None)

    # A conversation every line of which the play has not is no conversation. The
    # module's own how-to-play is the one this happens to: nothing in the source
    # starts it (the converter keeps it in the room of conversations nothing
    # carries for that reason), and its only line is the original's instruction for
    # talking to people. It goes with its line, and the caller takes it out of the
    # document and out of the conversations nothing carries - named in the run,
    # with the line, since this repo keeps what it is done with rather than letting
    # it go quiet.
    if not entries:
        return None

    return {"id": resref, "entries": entries}


# What the document itself names, definition by definition.
#
# The rule the converter now follows (decided 2026-12-31): a blueprint the
# module ships is carried only where something in the document reaches it. A
# shipped .uti or .utc no area places and nothing else names is left out, so a
# catalogue the toolset shows is a catalogue of things the game can meet - the
# source's own unused draft of Trinculo, the stock kit no creature was given.
# The reason to carry one anyway is a guess about the author's intent (a script
# we cannot read might spawn it; a later reading might find the placement we
# missed), and both guesses are cheaper to reverse than to keep showing an
# author things that are not in their game. Undoing it is deleting this pass's
# call in build_module; the rest of the converter needs no change.
#
# "Names" rather than "places", because some things are reached without being
# put down: the castle key opens a chest's lock (`requires.carries`), and
# Sebastian in a camp in the woods is brought in by a SpawnPerson action.
#
# The walk is over the document as it was written, in the fields the schema
# says reference a definition (ModuleSchemas.md):
#
#   occupant.creature                     a creature definition
#   provisions[] and contents[]           item definitions, nesting included
#   SpawnPerson's second parameter        a creature definition
#   GiveThing's parameter                 an item definition
#   requires.carries                      an item definition, on a choice, an
#                                         arrival or a use
def _named_by_the_document(doc):
    """The definition ids the document reaches: (creatures, things)."""
    creatures, things = set(), set()

    def carried(requires):
        if isinstance(requires, dict) and isinstance(requires.get("carries"), str):
            things.add(requires["carries"])

    def held(placements):
        for placement in placements or []:
            if not isinstance(placement, dict):
                continue
            if isinstance(placement.get("id"), str):
                things.add(placement["id"])
            held(placement.get("contents"))

    def did(actions):
        for action in actions or []:
            if not isinstance(action, dict):
                continue
            params = action.get("action_params")
            params = params if isinstance(params, list) else []
            if action.get("action") == "SpawnPerson" and len(params) > 1:
                creatures.add(params[1])
            if action.get("action") == "GiveThing" and params:
                things.add(params[0])
            carried(action.get("requires"))

    def choices(options):
        for option in options or []:
            if isinstance(option, dict):
                carried(option.get("requires"))

    def person(record):
        if not isinstance(record, dict):
            return
        if isinstance(record.get("creature"), str):
            creatures.add(record["creature"])
        held(record.get("provisions"))

    for region in doc.get("regions") or []:
        for location in region.get("locations") or []:
            for space in location.get("spaces") or []:
                held(space.get("provisions"))
                for record in space.get("occupants") or []:
                    person(record)
                did(space.get("actions"))
                choices(space.get("options"))

    for talk in (doc.get("conversations") or {}).get("conversation_definitions") or []:
        for entry in talk.get("entries") or []:
            did(entry.get("actions"))
            choices(entry.get("options"))

    for thing in (doc.get("items") or {}).get("item_definitions") or []:
        for use in thing.get("uses") or []:
            carried(use.get("requires"))
    return creatures, things


def _one_person(doc, report):
    """Make each pair ONE_PERSON names one person, placed once and moved.

    In place, after the document is assembled (and after the moves block, which
    writes the talks a script's own move arrives to), so every reference the
    document holds is there to be renamed. For each row: the later placement's
    record is taken out of its space, what only it carried - its conversation,
    and its appearance where the first placement states none - is written onto
    the one that stays, every reference to its tag is renamed to the other's,
    and a MovePerson standing them in the later place is put at the head of the
    room the play leaves the first place by, guarded as a first arrival
    (`requires: {visited: false}`), so the person is there before the room is
    drawn and their talk is offered where it played.

    A tag the document does not hold is not an error here: the run reports what
    it merged and what it did not find, and check_module has no opinion on a
    table's row.
    """
    spaces = []
    for region in doc.get("regions") or []:
        for location in region.get("locations") or []:
            for space in location.get("spaces") or []:
                if isinstance(space, dict):
                    spaces.append(space)
    by_id = {space.get("id"): space for space in spaces if isinstance(space.get("id"), str)}
    arrivals = {}                 # space id -> the MovePerson actions, in table order
    merged, not_found = [], []
    for row in ONE_PERSON:
        stay, duplicate = row["stay"], row["duplicate"]
        survivor = None
        placed_again = []
        for space in spaces:
            occupants = space.get("occupants")
            if not isinstance(occupants, list):
                continue
            kept = []
            for person in occupants:
                if not isinstance(person, dict) or person.get("id") != duplicate:
                    kept.append(person)
                    continue
                placed_again.append(person)
                report["people_placed"] -= 1
                report["placements"] -= _placements_written(person.get("provisions", []))
            space["occupants"] = kept
        for space in spaces:
            for person in space.get("occupants") or []:
                if isinstance(person, dict) and person.get("id") == stay:
                    survivor = person
                    break
            if survivor is not None:
                break
        if survivor is None or not placed_again:
            not_found.append("%s and %s, which this module does not place as a pair"
                             % (stay, duplicate))
            continue
        later = placed_again[0]
        if isinstance(later.get("conversation"), str) and later["conversation"]:
            survivor["conversation"] = later["conversation"]
        if "appearance" not in survivor and isinstance(later.get("appearance"), str):
            survivor["appearance"] = later["appearance"]
        _renamed_in(doc, duplicate, stay)
        to = [str(part) for part in row["then"]]
        arrivals.setdefault(str(row["from"]), []).append({
            "action": "MovePerson", "action_params": [stay] + to,
            "requires": {"visited": False}})
        merged.append("%s is %s, who moves to %s" % (
            duplicate, stay, " / ".join(to[:2])))
    for space_id, actions in arrivals.items():
        space = by_id.get(space_id)
        if space is None:
            not_found.append("the room %s, which this module does not hold" % space_id)
            continue
        space["actions"] = actions + list(space.get("actions") or [])
    report["one_person"] = merged
    report["one_person_not_found"] = not_found


def _renamed_in(node, old, new):
    """Rename a tag through a document: every reference to one person, in place.

    What refers to a person by tag is a condition asking after them
    (`requires.occupant`, on a choice or an action) and the three actions that
    name one already in the module (ONE_PERSON_VERBS). A person's own record
    carries the tag as `id`, which is not a reference and is not renamed here.
    """
    if isinstance(node, dict):
        if node.get("occupant") == old:
            node["occupant"] = new
        params = node.get("action_params")
        if node.get("action") in ONE_PERSON_VERBS and isinstance(params, list) \
                and params and params[0] == old:
            params[0] = new
        for value in node.values():
            _renamed_in(value, old, new)
    elif isinstance(node, list):
        for value in node:
            _renamed_in(value, old, new)


def _prune_to_what_is_named(doc, report):
    """Drop the definitions the document never reaches, naming them in the run.

    In place, because the sections are the caller's own lists and the run's
    counts are read off the document afterwards. What is dropped is recorded by
    id, so the run can say what a later decision would bring back.
    """
    creatures, things = _named_by_the_document(doc)

    def keep_only(key, named, dropped_at):
        section = doc.get(key) or {}
        field = {"items": "item_definitions", "creatures": "creature_definitions"}[key]
        records = section.get(field) or []
        kept = [record for record in records if record.get("id") in named]
        section[field] = kept
        report[dropped_at] = sorted(record.get("id", "") for record in records
                                    if record.get("id") not in named)

    keep_only("items", things, "things_dropped_unplaced")
    keep_only("creatures", creatures, "creatures_dropped_unplaced")

    # The run's counts describe the document the run wrote, not the source it
    # read: what was left out is in the two lists above and nowhere else. The
    # counts whose basis is kept as ids are trimmed to what the document holds,
    # so a count read off one is a count of what an author will see.
    kept_items = {record["id"] for record in doc["items"]["item_definitions"]}
    kept_creatures = {record["id"] for record in doc["creatures"]["creature_definitions"]}
    report["shipped_blueprints"] &= kept_items
    report["shipped_creatures"] &= kept_creatures
    report["named_from_the_table"] &= kept_items
    report["definitions_with_a_description"] &= kept_items
    report["creatures_named_from_the_table"] &= kept_creatures
    report["definitions_still_unnamed"] = [
        identifier for identifier in report["definitions_still_unnamed"]
        if identifier in kept_items]
    report["creature_definitions_still_unnamed"] = [
        identifier for identifier in report["creature_definitions_still_unnamed"]
        if identifier in kept_creatures]
    # "No name in the source" is the definitions still unnamed plus the ones the
    # names table named for them, which were unnamed until it did.
    report["definitions_without_a_name"] = len(
        set(report["definitions_still_unnamed"]) | report["named_from_the_table"])
    report["creature_definitions_without_a_name"] = len(
        set(report["creature_definitions_still_unnamed"])
        | report["creatures_named_from_the_table"])
    report["definitions"] = len(kept_items)
    report["creature_definitions"] = len(kept_creatures)


def build_module(source_path, module_id, system, region_name, resources, area_text=None,
                 item_text=None):
    """Turn the parsed resources into a module document plus a report.

    The shape follows the original rather than flattening it. A location is an
    area, and it offers only what that area holds: the doors out of it, the
    people standing in it with the conversation each one carries in its
    ScriptDialogue, and nothing else. A conversation's spaces live inside the
    area it happens in, so walking out of one is a plain option and not a jump.
    The module opens where the original opened - Mod_Entry_Area - rather than at
    a hub listing every place, which the original never had.
    """
    report = {
        "areas": [], "dialogues": [], "creatures": [],
        # Shipped blueprints the document never reaches, left out of it rather
        # than carried (see _prune_to_what_is_named, which states the rule).
        "things_dropped_unplaced": [], "creatures_dropped_unplaced": [],
        "empty_entry_texts": 0, "empty_reply_labels": 0,
        "key_hints_dropped": 0, "typos_mended": 0, "breaks_closed": 0,
        # What the play has not of the original's own teaching: the lines that went
        # out of the module whole because the whole line was an instruction for the
        # machine the original ran on (LINES_THE_PLAY_HAS_NOT), the lines the
        # reading left standing rather than close over (one that leaves the player a
        # choice, or one no dialogue holds), the conversations that went with them,
        # and the lesson this tool wrote in their place (LESSONS_THE_PLAY_TEACHES),
        # with anywhere that lesson could not stand.
        "lines_the_play_has_not": [], "lines_the_play_has_not_refused": [],
        "conversations_the_play_has_not": set(),
        "lessons_the_play_teaches": [], "lessons_nowhere_to_stand": [],
        "renamed_locations": [], "multi_target_replies": 0,
        "unreachable_entries": 0,
        "entry_area": "", "door_links": 0, "self_links": 0,
        "unresolved_links": [], "empty_areas": [],
        "placed_conversations": [], "unplaced_conversations": [],
        # What the conversations' own scripts did, where this tool could read
        # them out of their names (CONVERSATION_SCRIPTS), and what it could not:
        # the flags the source set, the people its scripts took away - its own
        # and the module's unattached ones, read from this tool's table
        # (LEAVING_CONVERSATIONS) - and every script name it met and had no
        # reading for.
        "scripts_from_the_table": set(), "scripts_not_read": set(),
        "guards_not_read": [], "openings_never_reached": [],
        # What the author hung on a creature, and what this tool read of it
        # (CREATURE_SCRIPTS): the lines a person says as a player arrives, and
        # every script on a creature that nothing reads and that is not one of
        # NWN's own handlers - the report line that makes the next one visible.
        "lines_said_on_arrival": [], "creature_scripts_not_read": set(),
        # What the source's own appearance says a creature is, where this tool
        # has words for it (APPEARANCES): each occupant written with one, by the
        # tag the module placed them under.
        "appearances_told": {},
        # What a placed thing's own lock asked for, read off the placement rather
        # than off a script (_the_key_a_lock_asks_for): the locks this tool wrote
        # a condition for, the ones naming a key the module does not ship, and
        # the ones two placements of one thing disagree about.
        "locks_from_the_source": set(), "locks_without_a_key": set(),
        "locks_two_ways": set(),
        # What the author's own words did where no script does, and where they
        # put a conversation nothing carries (GIVEN_BY_THE_WORDS,
        # CONVERSATIONS_THE_WORDS_PLACE) - the tool's reading of the words, which
        # the module's own notes say is the tool's.
        "given_by_the_words": [], "conversations_placed_by_the_words": set(),
        "placed_by_the_words_nowhere": [],
        # What a thing's own conversation said about it, where the box held one
        # line and no talk at all (SPOKEN_AS_WORDS): the words read as the thing's
        # own description, and any conversation this tool was told to read that
        # way and found to be a talk instead.
        "words_a_thing_speaks": [], "spoken_as_words_refused": [],
        "flags_from_the_source": {},
        "people_leaving_by_script": set(), "people_leaving_unwired": set(),
        # What the conversations' scripts did that is neither a flag nor a
        # departure: a line that killed the person it was spoken with, a line
        # that wounded the player, and where an ending's own departure script
        # would have written a MovePerson on a space a death answers instead.
        "people_killed_by_script": set(), "people_wounded_by_script": set(),
        # And where a conversation's own script sends somebody: the person, the
        # place, and the script that says so - a move of its own, which is the
        # other thing a line can do besides set a flag (p1d0seb_telenpc does
        # both, and the list of actions is what lets one line say so).
        "people_sent_by_script": set(),
        # And a move the play makes with them: the table reads the line the player
        # chose by as saying they go too ("(Go back to the boat with Trinculo)"),
        # which the source's own script does not say - it moves the person and
        # names no player - so the play's travelling is this tool's reading and is
        # named apart from the move above. Listed as "person to place (from
        # script)".
        "walks_the_play_goes_with": set(),
        # And where that move means a talk has to be offered: a person a script
        # sends somewhere carries their conversation with them, so the offer is
        # written in the area they arrive in as well as the one they came from
        # (see the moves block in build_module). Listed as "person in place (sent
        # by script)", and anything the table sends to a place the module does
        # not hold, or sends a person the module never held at all, is named
        # instead of being written nowhere.
        "talks_written_where_a_script_sends_them": set(),
        "sent_nowhere_to_be_met": [],
        "sent_the_module_never_held": set(),
        "departures_a_death_replaced": set(),
        "end_effects_with_nowhere_to_go": [],
        # The areas the module gives a player no way out of - the boss arena is
        # one - which the converter gives one back to: the way in, recorded
        # because it is the converter's link and not the module's.
        "no_way_out": [], "written_area_text": [], "text_for_no_area": [],
        "silent_creatures": [], "nameless_creatures": [], "spawned_creatures": [],
        "conversations_with_things": [],
        "conversations_nothing_starts": [],
        "exits_without_a_direction": 0, "exits_through_a_door": 0,
        # Which way each way out leads, and from what it was read: the ways out
        # that stand against an edge of the room they are in (see
        # _the_edge_a_way_out_stands_on), the ones where that edge calls the way
        # something else than the author's own map does, and the ways whose two
        # ends disagree with each other about which way they go.
        "exits_with_a_way_out_on_an_edge": 0,
        "exits_the_edge_calls_otherwise": [], "ways_that_do_not_line_up": [],
        "areas_with_sounds": [],
        "reachable_areas": 0, "unreachable_areas": [],
        # What the conversion of a placement found (see _catalogue): the things
        # themselves, what could be defined from them, and what could not.
        "definitions": 0, "definitions_without_a_name": 0, "containers": 0,
        # How much each container holds, as _container_slots wrote it: the items
        # schema's own field, which the source has no word for.
        "container_slots": {},
        "named_from_the_table": set(), "definitions_still_unnamed": [],
        "creatures_named_from_the_table": set(),
        "shipped_blueprints": set(), "stock_blueprints": 0,
        "definitions_with_a_description": set(),
        "blueprints_named_two_ways": set(),
        # What the source's own property lists said (see
        # _equip_from_the_source): the definitions written as equippable with
        # what they are worth in a fight, the things placed more than once whose
        # bonuses disagree, the things whose armour bonus this tool has no word
        # for the place of, and every property number it has no reading for.
        "equip_from_the_source": set(), "equip_two_ways": set(),
        "no_word_for_where_it_is_worn": set(), "properties_not_read": set(),
        # And what a use of a thing does, says and looks like, read off the same
        # lists (see _cast_from_the_source): the definitions given words (the
        # success message), the definitions given a look (the description), the
        # definitions given an effect, the things placed more than once whose
        # spells disagree, and the things that cast but state no one use to put
        # any of it on.
        "words_carried": set(), "looks_carried": set(), "healing_carried": set(),
        "casts_two_ways": set(), "casts_with_no_use": set(),
        # What a bash would take off a placed thing, where the area stated it
        # (see _catalogue): the definitions written with `aspects.breakable`, and
        # the things placed more than once whose numbers disagree.
        "breakable_from_the_source": set(), "breakable_two_ways": set(),
        # Scenery an author made something of, which the document therefore
        # places as a thing a space holds (see _catalogue): each is listed when
        # the resref is placed more than once, since the words and the verbs then
        # belong to the kind rather than to that one placement.
        "scenery_a_space_holds": [], "described_two_ways": set(),
        # The verbs the original offered on a placed thing, besides looking at it
        # (see _verbs_the_source_offers): how many definitions carry them, and the
        # things whose placements disagree about which they are.
        "verbs_from_the_source": 0, "verbs_two_ways": set(),
        # The uses this tool gave a definition because of the kind of thing it
        # is, no box being there to offer one (see VERBS_BY_KIND): a potion the
        # source put inside something is drunk.
        "verbs_from_the_kind": 0,
        # The uses this tool gave words to, the source's script not being here to
        # say them (see WORDS), listed as "definition/verb"; and the definitions
        # it gave the thing's own words to instead, whose box is then not carried
        # as a verb at all (see READ_AS_WORDS).
        "words_from_the_table": set(), "described_from_the_table": set(),
        # The words this tool writes itself, about a thing the author described
        # with nothing (ITEM_TEXT): each definition they were written on and the
        # words themselves, an entry naming a definition the module does not
        # hold, and an entry whose thing the source described after all, so the
        # source's words stand and the tool's are not written.
        "described_by_the_tool": {},
        "item_words_for_no_definition": set(),
        "item_words_not_written": set(),
        # An author's words about a thing nothing else identifies: a placement
        # with no resref cannot be defined by one, so its words have no home.
        "descriptions_without_a_place": [],
        "people_placed": 0, "people_without_a_tag": 0,
        "placements": 0, "placements_without_a_definition": 0,
        # The people the source placed twice under two tags and this run made
        # one (ONE_PERSON, _one_person), and any row of that table the document
        # did not hold a pair for.
        "one_person": [], "one_person_not_found": [],
        # What the placements are, by the source's own line between an item and a
        # placeable: a thing held inside something is a player's to pick up
        # (`takeable`), and one the area placed stands where it is.
        "takeable": 0,
        # The kinds a player may pick up at all, out of the definitions above -
        # the same line, read off the object type rather than the placement, and
        # the one the economy hangs on (see _catalogue).
        "takeable_definitions": 0,
        # What a takeable kind is worth: how many definitions carry an economy,
        # the resrefs whose placements disagree about the cost or the base item
        # the weight comes from, and the kinds this tool has no weight for
        # because TENTHS_BY_BASE_ITEM has no row for their base item.
        "economy_carried": 0, "costs_two_ways": set(),
        "base_items_two_ways": set(), "no_weight_for_the_kind": set(),
        "undefined_blueprints": set(),
        # The same, for the creatures subschema (see _creature_catalogue): what
        # the module defines about a person, and how much of it is NWN's palette
        # standing in as this module's own copy of a blueprint it does not ship.
        "creature_definitions": 0, "creature_definitions_without_a_name": 0,
        "stock_creatures": 0, "creature_definitions_still_unnamed": [],
        "shipped_creatures": set(),
        "placements_without_a_creature_definition": 0,
        "undefined_creatures": set(),
        # Which people the module means a player to fight, and what this tool
        # made of them (see FIGHTS, _creature_catalogue): the numbers written onto
        # a definition, the hostile creature it has no number for, the creatures
        # two areas placed with different numbers, and the module's own faction
        # table as it was read.
        "fight_numbers_written": set(), "hostile_creatures_without_numbers": set(),
        "creatures_placed_two_ways": set(),
        "hostile_factions": [], "faction_table": {},
        # What a conversation's script showed, which the source never wrote down
        # and this tool did (CONVERSATION_SCRIPTS, "shows"), and where a player
        # was offered a fight (see build_module).
        "shown_from_the_table": set(), "fights_offered": set(),
    }

    areas, dialogues, creatures = {}, {}, []
    contents, ifo, blueprints_shipped = {}, {}, {}
    faction_table = {}
    area_text = area_text or {}
    for resref, magic, data in resources:
        try:
            if magic == "ARE":
                a = read_area(data)
                a["resref"] = a["resref"] or resref
                areas[resref] = a
            elif magic == "GIT":
                contents[resref] = read_area_contents(data)
            elif magic == "FAC":
                # The module's faction table, which is what says whether a person
                # the module placed is one a player fights (_hostile_factions).
                # A module has one, named "Repute" by the toolset.
                faction_table = read_factions(data)
            elif magic == "DLG":
                d = read_dialogue(data)
                d["resref"] = resref
                dialogues[resref] = d
            elif magic == "IFO":
                ifo = read_module_ifo(data)
            elif magic == "UTC":
                creatures.append(read_creature(data) | {"resref": resref})
            elif magic == "UTI":
                #The items subschema is written from these: see _catalogue.
                blueprints_shipped[resref] = read_item(data)
        except Exception as ex:                       # a malformed resource
            report.setdefault("failed_resources", []).append("%s (%s): %s" % (resref, magic, ex))

    creatures.sort(key=lambda c: c["resref"])

    # An author's own description of a thing the document then has nowhere to
    # keep, which is a placement with no blueprint's name on it: the catalogue
    # defines a thing by the blueprint the module ships for it or by the
    # source's own resref, so a thing with neither is not in the items for its
    # words to be in either. Counted rather than dropped silently, since it is
    # the author's prose. Everything else the author described is a thing a
    # space holds, and _catalogue has already defined it.
    report["descriptions_without_a_place"] = sorted(
        ["a door: %s in %s: %s" % (door.get("Tag"), resref, door["Description"].strip())
         for resref, c in contents.items()
         for door in c.get("doors", [])
         if str(door.get("Description") or "").strip()
         and not str(door.get("TemplateResRef") or "").strip()]
        + ["scenery: %s in %s: %s" % (p.get("Tag"), resref, p["Description"].strip())
           for resref, c in contents.items()
           for p in c.get("placeables", [])
           if str(p.get("Description") or "").strip()
           and not str(p.get("TemplateResRef") or "").strip()])

    # A door or trigger names the waypoint or door it leads to, so index those
    # tags before resolving a link: the target names an object, not an area.
    # Where each of them stands is indexed beside it, because a way is read from
    # both of its ends: the end in the room a player leaves names which wall of
    # that room the way is in (_the_edge_a_way_out_stands_on), and the end it
    # puts them down on in the next room names whether the two areas agree with
    # each other at all.
    tag_owner = {}
    tag_at = {}
    for resref, c in contents.items():
        for kind in ("waypoints", "doors", "triggers"):
            for obj in c.get(kind, []):
                tag = obj.get("Tag")
                if tag:
                    tag_owner.setdefault(tag, resref)
                    tag_at.setdefault(tag, (resref, obj.get("at")))

    # A conversation the author left on a thing, where its line is the whole of
    # what he wrote about it: read as the thing's own words, which is what makes
    # the thing one a space holds (SPOKEN_AS_WORDS). Read before the catalogue,
    # since the words a placement carries are the definition's.
    spoken_as_words = _the_words_a_thing_speaks(contents, dialogues, report)

    # The items subschema: what the module's own blueprints define, plus the
    # containers it places and ships no blueprint for. Every placement in an area
    # is written as a reference into this, so it is built before the areas are.
    definitions, by_resref = _catalogue(blueprints_shipped, contents, report)

    # And the one description in a definition that is this tool's own, for the
    # things the author described with nothing (ITEM_TEXT). Written here, once
    # every word the source has is in its place, so that a thing the source
    # described keeps the source's words.
    _the_tools_own_words(definitions, item_text, report)

    # Names are settled first, so a link can offer its target by display name.
    taken = set()
    region_display, _ = _unique(region_name, taken, "Region")
    names = {}
    for resref in sorted(areas):
        # An area's Tag is the author's own handle for it, and the name this
        # module's doors and scripts know it by; its Name is what the game
        # shows a player. The handle is kept - the original's players would
        # know these places by it - except where an author left one at the
        # toolset's placeholder. Three areas here are called "Area001".
        source_name = _authored_name(areas, resref)
        loc_name, renamed = _unique(area_text.get(resref, {}).get("title", "") or source_name,
                                    taken, resref)
        if renamed:
            report["renamed_locations"].append(loc_name)
        names[resref] = loc_name

    # Which map square each area stands on, read from the source rather than
    # from the display name: a hand-written title says what a place is, and
    # never where it is.
    squares = {resref: _map_square(resref, areas[resref]["tag"], areas[resref]["name"])
               for resref in areas}
    by_square = {}
    for resref in sorted(areas):
        if squares[resref] != (None, None):
            by_square.setdefault(squares[resref], resref)

    # A conversation can hang on a creature the module ships but never places:
    # the original spawns it from a script, and a script is bytecode, which a
    # module document cannot read. The blueprint is then the only word on where
    # the creature belongs - it names the creature, and the conversation it
    # carries names the map square the author put it on - so it is offered in
    # the area standing on that square. That is a reading of the author's own
    # naming rather than something the module states, and the run counts it.
    blueprints = {c["resref"].lower(): c for c in creatures}
    placed_templates = set()
    for resref in contents:
        for creature in contents[resref].get("creatures", []):
            tpl = str(creature.get("TemplateResRef") or "").strip().lower()
            if tpl:
                placed_templates.add(tpl)
    spawned = {}
    for resref in sorted(blueprints):
        if resref in placed_templates:
            continue
        blueprint = blueprints[resref]
        convo = str(blueprint.get("conversation") or "").strip()
        if convo not in dialogues:
            continue
        square = _map_square(convo, blueprint.get("tag", ""))
        owner = by_square.get(square)
        if owner is None:
            continue
        spawned.setdefault(owner, []).append((blueprint, convo))

    # The creatures subschema: what the module's own blueprints define about a
    # person. Built beside the items section's catalogue and for the same reason:
    # every occupant is written as a reference into this, including the stock
    # blueprints it holds no record of.
    #
    # A person the module places in a faction that means a fight is one a player
    # fights here, which is read out of the module's own faction table: the
    # table names "Hostile", and a creature whose faction is that one, or a child
    # of it, is hostile. What the areas say about the creatures they place is
    # read first, since a definition carries the numbers of the placement it was
    # made from.
    hostile_factions = _hostile_factions(faction_table)
    report["faction_table"] = {str(index): entry["name"]
                               for index, entry in sorted(faction_table.items())}
    report["hostile_factions"] = sorted(
        "%d (%s)" % (index, faction_table[index]["name"]) for index in hostile_factions)
    creature_numbers, hostile_templates = _placed_creature_numbers(
        contents, hostile_factions, report)
    report["hostile_creatures_without_numbers"] = sorted(
        tpl for tpl in hostile_templates if tpl not in FIGHTS)
    creature_definitions, creature_by_resref = _creature_catalogue(
        blueprints, placed_templates, dialogues, report,
        creature_numbers, hostile_templates)
    # Who among the placed people a player can draw a weapon on: a hostile
    # placement whose definition carries the numbers to fight with (one this tool
    # has no figure for is reported above rather than offered as a fight it
    # cannot run).
    fighting = {tpl for tpl in hostile_templates if tpl in FIGHTS}
    fighting_ids = {creature_by_resref[tpl] for tpl in fighting
                    if tpl in creature_by_resref}

    def slug_of(resref):
        return names[resref].replace(" ", "_")

    def hub_of(resref):
        return "%s_hub" % slug_of(resref)

    entry_area = ifo.get("entry_area", "")
    if entry_area not in areas and areas:
        entry_area = sorted(areas)[0]      # a module that names none still opens somewhere
    report["entry_area"] = entry_area

    # -- the areas, each offering what it actually holds
    locations = []
    placed = set()
    inbound = {}                               # area -> the areas whose doors lead into it
    linked_out = {}                            # area -> whether any door or trigger leads out
    # Who a script brings into the module, by the id the document knows them by,
    # and the conversation they carry: read where they arrive (the `spawned`
    # loop below) and used again where a later script sends them on - a talk is
    # offered where the person stands, and that is not always where they first
    # appeared (see the moves block after this loop).
    spawned_people = {}
    # The same reading for the people the module itself places, by id: the
    # conversation they carry and the name a talk to them is offered under. Read
    # where each area's own creatures are (below) and used in the same moves
    # block - a placed person a script walks out of an area is met in the area
    # they walk into, so the offer has to be written there as well.
    placed_people = {}
    for resref in sorted(areas):
        loc_name, slug = names[resref], slug_of(resref)
        hub_id = hub_of(resref)
        c = contents.get(resref, {})
        written = area_text.get(resref, {})
        options, spaces = [], []
        who = []                               # who can be talked to, for the options
        people = []                            # the same reading, as records
        offered = set()                        # conversations this area already offers
        # What arriving in this area does, over and above showing it: what the
        # original's area OnEnter script did. Written on the hub, which is where
        # a player walks in, and run in the order it is listed here.
        arrivals = []

        # Who is here. A placed creature carries its conversation in
        # Conversation, which names a dialogue this module holds. One that
        # names none is still standing in the area: it is listed as being
        # here, so a room's people are all of its people, and said to have
        # nothing to say, so its name is not a door that opens on nothing.
        for creature in c.get("creatures", []):
            convo = _conversation_of(creature, dialogues, blueprints)
            given = str(creature.get("FirstName") or "").strip()
            person = _person(creature, given, convo, by_resref,
                             creature_by_resref, report)
            # Everything the author hung on this creature that nothing reads,
            # named once: a script on a creature is the one part of the source
            # this tool can pass over without saying so (CREATURE_SCRIPTS).
            _the_creature_scripts_not_read(_creature_events(creature),
                                           dialogues, report)
            if not person["id"]:
                # A creature with no tag has no id to be known by, so it is
                # counted rather than written as a record nothing can name.
                report["people_without_a_tag"] += 1
            else:
                people.append(person)
                # And who they are, for the moves block below: the conversation
                # they carry - none, for somebody with nothing to say - and the
                # name a talk to them is offered under. A person a script sends
                # somewhere is met in the area they arrive in, and a talk written
                # there has to name them: by name here, as the area they came from
                # does. Read for everybody placed rather than only for those who
                # talk, because the question the moves block asks of this map is
                # whether the person exists at all.
                placed_people[person["id"]] = {
                    "conversation": convo,
                    "label": given or str(creature.get("Tag") or "").strip(),
                    "where": loc_name}
            # A line the author put in this person's mouth as a player comes
            # near: said on every arrival, which is what OnPerception firing on
            # a player it notices comes to. Unguarded and after whatever else
            # arriving here does, so a room that greets a player says where they
            # are first and who spoke second (ModuleText.space_text).
            said = _script_on_a_creature(
                creature.get("ScriptOnNotice")).get("says")
            if said and person["id"]:
                arrivals.append({"action": "Speak",
                                 "action_params": [person["id"], said]})
                report["lines_said_on_arrival"].append(
                    "%s in %s: %s" % (person["id"], loc_name, said))
            if convo:
                placed.add(convo)
                offered.add(convo)
                # An option needs something to call the speaker, so a creature
                # the author left unnamed falls back to the handle it was
                # placed under, which is at least the author's own word.
                label = given or str(creature.get("Tag") or "someone").strip()
                who.append(label)
                # Read once: an opening's own reading of its guards is added to
                # the run, so asking the same conversation twice would report
                # the same thing twice.
                openings = _conversation_openings(
                    dialogues[convo], "%s in %s" % (convo, loc_name), report)
                for index, requires in openings:
                    options.append(_conversation_option("Talk to %s" % label,
                        convo, index, requires, person["id"]))
                # A person the author's own OnPerception puts a word in the
                # player's way: they begin the conversation they carry as the
                # player arrives, once, and before they are spoken to. It is the
                # same guarded arrival the camp has for Sebastian (the `spawned`
                # loop below), and for the same reason - a document has no
                # events, so what the event did becomes what arriving does.
                if person["id"] and _script_on_a_creature(
                        creature.get("ScriptOnNotice")).get("speaks_first"):
                    for index, requires in openings:
                        arrivals.append({
                            "action": "StartConversation",
                            "action_params": [convo, "e%02d" % index],
                            "requires": _a_condition(requires, person["id"],
                                                     first_arrival=True)})
            elif given:
                # Present, but carries no dialogue: named in the record and
                # nothing to say. The run counts them apart from the people
                # above, who can be talked to.
                report["silent_creatures"].append("%s in %s" % (given, loc_name))
            else:
                # Somewhere in the area is a creature the module never named -
                # one of the original's ambient things. Its handle is an engine
                # resref, which is not a name to put in front of a player, so
                # the record holds it unnamed and the run says what it is: the
                # game says something is here rather than reading out a resref.
                report["nameless_creatures"].append(
                    "%s in %s" % (str(creature.get("Tag") or "?").strip(), loc_name))
            # A person the module placed in a faction that means a fight is
            # someone a player can draw a weapon on. The original did it in the
            # world - walk up and attack - where a module document asks first,
            # so the fight is an option here and a space of its own in this
            # location, which is where a conflict happens. The option names the
            # person the way the offer to talk to them does, so it goes when
            # they do; the fight itself starts from them by their module id,
            # which is what Game._opponent_for reads their numbers from.
            tpl = str(creature.get("TemplateResRef") or "").strip().lower()
            if person["id"] and creature_by_resref.get(tpl) in fighting_ids:
                fight_id = "%s_fight_%s" % (slug, _safe_id(person["id"]))
                label = given or str(creature.get("Tag") or "").strip()
                options.append({"label": "Attack %s" % label, "goto": fight_id,
                                "requires": {"occupant": person["id"]}})
                spaces.append({
                    "id": fight_id,
                    "actions": [{"action": "StartExtendedConflict",
                                 "action_params": [person["id"]]}],
                    "text": "You square up to %s." % label,
                    "options": [{"label": "Continue", "goto": hub_id}],
                })
                report["fights_offered"].add("%s in %s" % (person["id"], loc_name))

        # A creature the module never places, brought here by a script: the
        # script is bytecode, which a module document cannot run, so what the
        # document says is what the script did - walking into this area puts
        # them in it (SpawnPerson). That is why they are not written as an
        # occupant: they are not standing here until a player has walked in, and
        # the game's own account of a room's people is then true of the room.
        # What the script did once, the action does once: a person already
        # standing somewhere in the module is not placed again, so a second
        # walk-in neither duplicates them nor brings back somebody who has been
        # moved away (Game._spawn_person).
        #
        # The talk the script led into is offered the same way it is for anybody
        # else - "Talk to ...", asking for them by name - and the opening it
        # began on is begun on the first arrival too (StartConversation, asking
        # for a place not yet visited), so a player who walks in meets them and
        # hears the line the original played, rather than finding them standing
        # there in silence.
        for blueprint, convo in spawned.get(resref, []):
            if convo in offered:
                continue
            offered.add(convo)
            placed.add(convo)
            label = str(blueprint.get("first_name") or "").strip() or resref
            who.append(label)
            # A person the module ships but never places has no placement of
            # their own to be known by, so the blueprint's tag is theirs - and
            # nothing is written over the definition, which already carries the
            # blueprint's name and the dialogue it hangs on.
            person = _person({"Tag": blueprint.get("tag"),
                              "TemplateResRef": blueprint.get("resref")},
                             "", "", by_resref, creature_by_resref, report)
            report["spawned_creatures"].append(
                "%s in %s (blueprint %s)" % (label, loc_name, blueprint.get("resref")))
            spawned_people[person["id"]] = {"conversation": convo, "label": label,
                                            "where": loc_name}
            arrivals.append({"action": "SpawnPerson",
                             "action_params": [person["id"], person["creature"]]})
            for index, requires in _conversation_openings(
                    dialogues[convo], "%s in %s" % (convo, loc_name), report):
                options.append(_conversation_option("Talk to %s" % label,
                    convo, index, requires, person["id"]))
                arrivals.append({
                    "action": "StartConversation",
                    "action_params": [convo, "e%02d" % index],
                    "requires": _a_condition(requires, person["id"],
                                             first_arrival=True)})

        # A conversation can hang on a thing as well as on a person: the toolset
        # gives a placeable or a door one when using it should say something -
        # the door out of Sebastian's camp, which asks before it sends a player
        # through - and the field sits on the object, where a creature's does.
        # Where a script on the thing is what starts it, it is a thing to do in
        # the area, so it is offered among what the area holds rather than as a
        # way on; where nothing starts it, the thing is a thing and its dialogue
        # joins the conversations nothing carries, rather than offering a line a
        # player of the original could not have heard.
        for obj in c.get("placeables", []) + c.get("doors", []):
            convo = _object_conversation(obj, dialogues)
            if not convo or convo in offered:
                continue
            if convo in spoken_as_words:
                # Its box held one line and nothing else, so the line is the
                # thing's own words now and the tree is offered by looking at it
                # (_the_words_a_thing_speaks). There is no talk here to report as
                # one nothing starts.
                continue
            if not _starts_its_conversation(obj):
                report["conversations_nothing_starts"].append(
                    "%s on %s in %s" % (convo, str(obj.get("Tag") or "a thing"), loc_name))
                continue
            offered.add(convo)
            placed.add(convo)
            report["conversations_with_things"].append("%s in %s" % (convo, loc_name))
            # No occupant: the option is offered for the thing it hangs on, and
            # the document moves people out of spaces rather than things
            # (ScriptsAndState.md §3, "People move, and leave"), so there is
            # nothing whose going would take the option away.
            for index, requires in _conversation_openings(
                    dialogues[convo], "%s on %s in %s" %
                    (convo, str(obj.get("Tag") or "a thing"), loc_name), report):
                options.append(_conversation_option(_object_label(obj, dialogues[convo]),
                    convo, index, requires))

        # Where you can go. Each door out resolves to the area holding the object
        # it names; a door onto the same area, and one naming something absent,
        # are reported rather than turned into a move. A trigger is always a way
        # on, however far it carries a player; a door object is offered as a
        # door only where the area's own words call it one.
        door_in_prose = _says_doorway(dialogues, contents, resref)
        targets = {}
        for kind in ("doors", "triggers"):
            for obj in c.get(kind, []):
                linked = obj.get("LinkedTo")
                if not linked:
                    continue
                report["door_links"] += 1
                owner = tag_owner.get(linked)
                if owner is None:
                    report["unresolved_links"].append("%s -> %s" % (obj.get("Tag"), linked))
                elif owner == resref:
                    report["self_links"] += 1
                else:
                    # Doors are read first, so a link reachable both ways is
                    # offered as the door, which is the one a player can see.
                    # The object's own place is kept beside that, and the place
                    # the link puts a player down on in the next area, since
                    # between them they are the whole of what the module says
                    # about which way this way goes.
                    landing_area, landing_at = tag_at.get(linked, (None, None))
                    if landing_area != owner:
                        landing_at = None
                    if kind == "doors" and door_in_prose:
                        targets[owner] = ("door", obj.get("at"), landing_at)
                    else:
                        targets.setdefault(owner, ("way", obj.get("at"), landing_at))
                    inbound.setdefault(owner, set()).add(resref)
        exits = [_inline(names[r]) for r in sorted(targets, key=lambda r: names[r])]
        linked_out[resref] = bool(targets)
        for target in sorted(targets, key=lambda r: names[r]):
            to_name = _inline(names[target])
            # The way is one choice on the hub, naming the destination area's hub
            # space directly: a goto may name a space anywhere in the module, and
            # the game carries the player to the destination location. No space in
            # between is needed to hold a ChangeLocation.
            destination = hub_of(target)
            kind_of_the_way, way_out_at, landing_at = targets[target]
            # Which way it lies: where the original's own map puts the next
            # place, and only where no square answers, the edge of this room the
            # way out stands on. The map is the island's own layout, which is what
            # a player is being told about; the edge is the room's geometry, and
            # a doorway in a room's south wall says nothing about where the place
            # behind it lies.
            noted = _compass(squares[resref], squares[target])
            edge = _the_edge_a_way_out_stands_on(way_out_at, areas[resref])
            way = noted or edge
            if not way:
                # Counted when there was no direction to give at all; a name
                # that says the way itself is not a gap.
                report["exits_without_a_direction"] += 1
            elif edge:
                report["exits_with_a_way_out_on_an_edge"] += 1
                if noted and noted != edge:
                    # The author's own level and his own map disagree about which
                    # way this way goes. The map is where the place is, so the map
                    # wins and the room's own wall is what is wrong; the
                    # disagreement is his either way, and is named.
                    report["exits_the_edge_calls_otherwise"].append(
                        "%s -> %s: out by the %s, the author's map says %s"
                        % (loc_name, to_name, edge, noted))
            # The two ends of one way, read against each other: a way out on one
            # area's north edge should put a player down on the other's south
            # edge. Where the author's own two ends disagree the way is still
            # offered, and the disagreement is reported rather than smoothed
            # over - it is his placement, and the player walks it either way.
            landing = _the_edge_a_way_out_stands_on(landing_at, areas[target])
            if edge and landing and OPPOSITE_EDGE[landing] != edge:
                report["ways_that_do_not_line_up"].append(
                    "%s -> %s: out by the %s, in by the %s"
                    % (loc_name, to_name, edge, landing))
            if way and _says_direction(names[target], way):
                way = ""
            if kind_of_the_way == "door":
                # The original's own way of putting it: Stephano tells a player
                # to take the door behind them, not to walk north-west.
                report["exits_through_a_door"] += 1
                options.append({"label": "Take the door to %s" % to_name, "goto": destination})
            elif way:
                options.append({"label": "Go %s to %s" % (way, to_name), "goto": destination})
            else:
                options.append({"label": "Go to %s" % to_name, "goto": destination})

        if not options:
            report["empty_areas"].append(loc_name)
            options = [{"label": "There is nothing here to do.", "goto": hub_id}]

        # An area with no description of its own still says what a player can
        # see in it: the ground it is built on, what stands on that ground, and
        # where each way out leads. Who is here is the records' (below), and the
        # game's words.
        setting = _setting_clause(areas[resref])
        scene = _scenery_of(c.get("placeables", []))
        if setting and len(scene) > 1:
            where = "In %s: %s." % (setting, _and_list(scene))
        elif setting and scene:
            # One thing in the area is not a list: it reads as an aside.
            where = "In %s, with %s." % (setting, scene[0])
        elif setting:
            where = "In %s." % setting
        else:
            where = _sentence(scene)

        # Hand-written text stands in for the composed scene and nothing else:
        # where the ways out lead is read from the module, so it stays true as
        # the module changes under the words.
        if written.get("description"):
            where = written["description"]

        heard = _heard(c.get("sounds", []))
        if heard:
            report["areas_with_sounds"].append(loc_name)

        # Who is here is not written out here. It is said by the records below
        # and put into words by the game when it shows a space, so a name stays
        # true after someone has moved and the fact is not written twice
        # (Documentation/ScriptsAndState.md, piece 2). What a person is called
        # and whether they can be spoken to is the placement's words over the
        # blueprint's, which is the answer the definitions already hold, so the
        # game reads it there rather than from a sentence here.
        about = ["You are in %s." % _inline(loc_name)]
        if where:
            about.append(where)
        if heard:
            about.append("You can hear %s." % _and_list(heard))
        if exits:
            about.append("Ways on: %s." % _and_list(exits))

        spaces.insert(0, {
            "id": hub_id,
            # The room's own words are the first thing arriving does, so that an
            #	arrival which begins a talk still says where the player is, and
            #	says it before the talk does (Game._run_actions runs the list in
            #	order, and _start_conversation shows the room itself).
            "actions": [{"action": "ShowText", "action_params": []}] + arrivals,
            "text": "\n".join(about), "options": options,
        })
        # What is here, as records rather than words: the things the module
        # placed in this area - the chest and bag it put things in, each with
        # what is inside, and the scenery the author wrote words about, which a
        # room offers to look at all the same - and who stands in it. The
        # records are what the game reads, and they are the whole account of who
        # is here: the words are built from them when a space is shown, so none
        # is written here (Documentation/ScriptsAndState.md, pieces 1 and 2).
        # Which things those are is _held_in_a_space's to say, and it is the same
        # rule the catalogue defines them by.
        provisions = [_placement(thing, by_resref, report)
                      for thing in c.get("placeables", []) + c.get("doors", [])
                      if _held_in_a_space(thing)]
        if provisions:
            spaces[0]["provisions"] = provisions
        # Everyone standing in the area, and an empty list where nobody is: the
        # record is what a condition asks about, and the game builds the words
        # from it, so an area that recorded nobody is written as one that holds
        # nobody rather than one the document says nothing about. The two read
        # alike when shown - a space holding nobody says nothing about anybody
        # (ModuleText.here_lines) - so what the record carries is the module's
        # account of its own areas, not a sentence a player is told.
        spaces[0]["occupants"] = people
        report["people_placed"] += len(people)
        report["placements"] += _placements_written(provisions) + sum(
            _placements_written(person.get("provisions", [])) for person in people)
        locations.append({"name": loc_name,
                          "description": " ".join(about[1:]),
                          "spaces": spaces})

    # -- a person a script sends somewhere else
    # A conversation is offered where the person who carries it stands, which the
    # converter reads off the area's own placement - and that reading is the
    # area the person is placed in. A person a script moves is placed in the area
    # they came from and stands in another one from the moment that line is
    # spoken (p1d0seb_telenpc sends Sebastian back to the boat), so the offer has
    # to be written where they arrive as well, or the flag that line sets would
    # open an opening nothing could ever ask for.
    #
    # What is written is the same offer the area they came from carries, opening
    # by opening, with the same condition: each asks for the person by name
    # (`occupant`), so exactly one of the two areas offers it and only while they
    # are there, and the module does not offer to speak to somebody who is not
    # (Game._requires_holds).
    #
    # Where a script sends whom is the table's own reading of it, checked against
    # the waypoint it names (CONVERSATION_SCRIPTS[...]["moves"]); the same reading
    # is what MovePerson carries, so the place the talk is offered in and the
    # place the person is sent to cannot come apart.
    #
    # The person may be one the module placed or one a script brought in, and both
    # are offered the same way: the offer asks for them by name, so the area they
    # left stops offering it the moment they walk out and the area they walked
    # into offers it instead. That is the whole of what a player sees of a move -
    # and it is what the source's own words promise on the kelp shore, where the
    # entry the sailor's walk-away leads to is "The sailor has ofishally left."
    locations_by_name = {loc["name"]: loc for loc in locations}
    for script in sorted(CONVERSATION_SCRIPTS):
        sent = CONVERSATION_SCRIPTS[script].get("moves")
        if not sent:
            continue
        who = spawned_people.get(str(sent["person"]))
        if not who:
            who = placed_people.get(str(sent["person"]))
        if not who:
            # The table names somebody this module never held, which is a fault
            # in the table rather than in the reading: named rather than passed
            # over, since a move nobody can be met by is a move nobody sees.
            report["sent_the_module_never_held"].add(
                "%s, sent by %s" % (str(sent["person"]), script))
            continue
        to = [str(part) for part in sent["to"]]
        loc = locations_by_name.get(to[1]) if len(to) >= 2 else None
        if loc is None:
            report["sent_nowhere_to_be_met"].append(
                "%s, sent by %s to %s" % (str(sent["person"]), script, " / ".join(to)))
            continue
        if not who["conversation"]:
            # Somebody who says nothing, walked somewhere: the move is written on
            # the line like anybody's (the report above), and there is no talk to
            # offer where they land - they are met as one of the room's people,
            # named and with nothing to say, which is what the kelp shore's sailor
            # is wherever he goes.
            continue
        hub = loc["spaces"][0]
        for index, requires in _conversation_openings(
                dialogues[who["conversation"]],
                "%s where %s sends them" % (who["conversation"], script), report):
            hub["options"].append(_conversation_option(
                "Talk to %s" % who["label"], who["conversation"], index, requires,
                str(sent["person"])))
        report["talks_written_where_a_script_sends_them"].add(
            "%s in %s (sent by %s)" % (who["label"], loc["name"], script))

    # -- an area with no door out of it
    # Two ways this happens in the source, and this module has the second. An
    # author may move the player himself - a room whose script sends them on is
    # common - or he may simply never finish the way out, which is what the boss
    # arena here is: it was reached through an `x2_door_tib_01` in the great hall
    # that targets a waypoint and not a door, so the way in is one-way, and the
    # only other transition the area holds is a stock `newtransition` trigger
    # with no destination and no script, standing exactly where the player lands.
    # The two scripts the author wrote for the fight, read out of the module's own
    # `.nss` (`p1_b12_final_ft` is `BeginConversation`, `p1_b12_final_tn` is
    # `SurrenderToEnemies` and nothing else), move nobody. ccady walked it on
    # 2026-12-26 and found no way out, which is what the data says.
    #
    # A module document runs no scripts, so a player who could not leave would be
    # stuck in a save. The way back the player came in by is offered instead, and
    # recorded, because it is the converter's link and not the module's - and the
    # offer stands in the first case too, where the source's own script would have
    # moved them somewhere else, since that script is not here to run.
    for resref in sorted(areas):
        loc = locations_by_name[names[resref]]
        if linked_out.get(resref):
            continue
        back = sorted(inbound.get(resref, ())) or [entry_area]
        back = back[0]
        if back == resref:
            back = entry_area
        loc["spaces"][0]["options"].append({"label": "Leave", "goto": hub_of(back)})
        # The way back is a line like any other way out, so the text says it too.
        leads_on = "Ways on: %s." % _inline(names[back])
        loc["spaces"][0]["text"] = "%s\n%s" % (loc["spaces"][0]["text"], leads_on)
        loc["description"] = "%s %s" % (loc["description"], leads_on)
        report["no_way_out"].append("%s -> %s" % (loc["name"], names[back]))

    # -- each conversation, as a record of its own: every dialogue this module
    #    holds, in the section the game expands into spaces where one is offered
    #
    # A definition belongs to the document rather than to an area: the game
    # reads it once and lays its entries into the location whose choice offers
    # it, so the same conversation is not written twice for two carriers.
    #
    # Who carries each conversation, by the id the occupant record gives them -
    # the tag the module placed them under, which is what an option's condition
    # names and what a leaving script moves. A conversation a thing carries has
    # none, since the document moves people out of spaces and not things.
    carrier = {}
    for resref in sorted(areas):
        c_here = contents.get(resref, {})
        for creature in c_here.get("creatures", []):
            convo = _conversation_of(creature, dialogues, blueprints)
            tag = str(creature.get("Tag") or "").strip()
            if convo and tag:
                carrier.setdefault(convo, tag)
        for blueprint, convo in spawned.get(resref, []):
            tag = str(blueprint.get("tag") or "").strip()
            if convo and tag:
                carrier.setdefault(convo, tag)
    conversation_definitions = []
    for resref in sorted(dialogues):
        if resref in spoken_as_words:
            # Its one line is a thing's description now, and nothing names it as
            # a conversation any more: kept as one, it would be prose in the file
            # and nowhere in the play.
            continue
        _record_scripts(dialogues[resref], report)
        definition = _conversation_definition(
            dialogues[resref], resref, report, carrier.get(resref, ""))
        if definition is None:
            # Every line of it is one the play has not (LINES_THE_PLAY_HAS_NOT),
            # so there is nothing in it to play: it goes, and it leaves the room of
            # conversations nothing carries below with it.
            report["conversations_the_play_has_not"].add(resref)
            continue
        conversation_definitions.append(definition)

    # A conversation nothing carries, which the module's own words place: offered
    # in the area the scene happens in, by its opening line, unguarded - which is
    # what the source's own StartingList says and what the OnEnter script the
    # author never wrote would have come to (CONVERSATIONS_THE_WORDS_PLACE). It
    # is placed, so the room below is not where it is kept.
    for resref in sorted(CONVERSATIONS_THE_WORDS_PLACE):
        if resref not in dialogues:
            continue
        area = CONVERSATIONS_THE_WORDS_PLACE[resref]
        loc = locations_by_name.get(names.get(area, ""))
        if loc is None:
            report["placed_by_the_words_nowhere"].append(resref)
            continue
        for index, requires in _conversation_openings(
                dialogues[resref], "%s where its own words put it" % resref, report):
            loc["spaces"][0]["options"].append(_conversation_option(
                _opening_line(dialogues[resref]) or resref, resref, index, requires))
        placed.add(resref)
        report["conversations_placed_by_the_words"].add(
            "%s in %s" % (resref, loc["name"]))

    report["placed_conversations"] = sorted(placed)

    # A conversation no placed creature carries cannot be walked into: the
    # original starts it from a script, which a module document cannot express.
    # Keep it rather than drop the text, in a place that says so and is reached
    # from the entry area.
    unplaced = [r for r in sorted(dialogues)
                if r not in placed and r not in spoken_as_words
                and r not in report["conversations_the_play_has_not"]]
    report["unplaced_conversations"] = unplaced
    if unplaced:
        u_name = "Unplaced conversations"
        u_slug = u_name.replace(" ", "_")
        u_hub = "%s_hub" % u_slug
        u_options = []
        for resref in unplaced:
            # Named by what it opens with, not by its resref: a player picking
            # from this list should read the line, and the run names the resref
            # it came from for whoever has to go and place it properly. Nothing
            # reaches one of these, so no option here says who has to be present.
            for index, requires in _conversation_openings(
                    dialogues[resref], "%s (nothing starts it here)" % resref, report):
                u_options.append(_conversation_option(
                    _opening_line(dialogues[resref]) or resref, resref, index, requires))
        u_options.append({"label": "Leave", "goto": hub_of(entry_area)})
        u_spaces = [
            {"id": u_hub,
             "actions": [{"action": "ShowText", "action_params": []}],
             "text": "The module holds these conversations, but nothing in it "
                     "starts them: the original opens one from a script, and a "
                     "thing that carries one speaks it only "
                     "where an event on the thing does. They are kept here so "
                     "the text is not lost.",
             "options": u_options},
        ]
        locations.append({"name": u_name,
                          "description": "Dialogues the module holds that nothing starts.",
                          "spaces": u_spaces})
        for loc in locations:
            if loc["name"] == names.get(entry_area):
                loc["spaces"][0]["options"].append({"label": u_name, "goto": u_hub})

    # -- the entry area is where the module opens
    for loc in locations:
        if loc["name"] == names.get(entry_area):
            loc["spaces"][0]["start"] = True

    # -- how much of the map is walkable from the entry, for the report
    seen, frontier = set(), [entry_area] if entry_area in areas else []
    while frontier:
        here = frontier.pop()
        if here in seen or here not in areas:
            continue
        seen.add(here)
        c = contents.get(here, {})
        for kind in ("doors", "triggers"):
            for obj in c.get(kind, []):
                owner = tag_owner.get(obj.get("LinkedTo", ""))
                if owner and owner != here:
                    frontier.append(owner)
    report["reachable_areas"] = len(seen)
    report["unreachable_areas"] = sorted(names[r] for r in areas if r not in seen)

    report["areas"] = sorted(areas)
    report["dialogues"] = sorted(dialogues)
    report["creatures"] = ["%s (%s)" % (c["first_name"], c["tag"])
                           for c in creatures if c["first_name"]]
    report["written_area_text"] = sorted(r for r in area_text if r in areas)
    # A key the source does not have is a typo or an area that has gone: both
    # are worth saying rather than dropping the text without a word.
    report["text_for_no_area"] = sorted(r for r in area_text if r not in areas)

    # How much each container holds, read off the placements now that every one of
    # them is written: the items schema's field, which the source has no word for
    # and the toolset would otherwise have to fill in again after this run.
    _container_slots(definitions, locations, report)

    # The readings in this module that are this tool's rather than the source's
    # statement, said in the module's own notes. Everything else this run writes
    # is the source read - a field, a script's bytecode, an area's own text - and
    # where the notes above speak of a reading rather than a statement they say
    # whose it is. These three are the ones a reader of the file alone could take
    # for the author's own, so each is named here as well as in the run, and a run
    # that made none of them says nothing.
    notes_of_the_tool = []
    if report["given_by_the_words"]:
        notes_of_the_tool.append(
            "A line of the author's own words hands the play a thing, where no script "
            "does: %s. The words are all there is of it, and the thing is placed "
            "nowhere else - so that the play comes to carry it is this tool's reading "
            "of what the line says, not the source's statement." %
            "; ".join(report["given_by_the_words"]))
    if report["conversations_placed_by_the_words"]:
        notes_of_the_tool.append(
            "A conversation the engine would have opened from a script, and the author "
            "wrote none, is offered where the scene's own words put it: %s. The place "
            "is this tool's reading of those words." %
            "; ".join(sorted(report["conversations_placed_by_the_words"])))
    if report["locks_from_the_source"]:
        notes_of_the_tool.append(
            "A thing the source locked keeps its lock here as a condition on the verb "
            "that opens it: %s. The lock is the placement's own field and not a script, "
            "but that a lock becomes a condition on a use is this tool's reading." %
            "; ".join(sorted(report["locks_from_the_source"])))
    if report["words_a_thing_speaks"]:
        notes_of_the_tool.append(
            "A line the author wrote in a thing's `Conversation` box, where that "
            "conversation is the one line and nothing starts it, stands here as the "
            "thing's own words: %s. The words are his and are read from the source; "
            "that a box meant for a talk becomes the thing's description is this "
            "tool's reading." % "; ".join(report["words_a_thing_speaks"]))

    doc = {
        "version": "module-schema-draft-1",
        "module": module_id,
        "system": system,
        "_notes": [
            "Converted from %s by Phase2/Tools/nwn_to_module.py." % source_path,
            "Phase 1 of this project built The Tempest as a Neverwinter Nights module; "
            "this is that adventure in the bcirpg module format.",
            "One location per area, opening where the original opened (%s). An area offers "
            "the doors out of it and the people in it, and a conversation plays inside the "
            "area it happens in." % (names.get(entry_area, entry_area) or "unknown"),
            "NWN areas carry no prose, so an area's line is synthesised and its description "
            "is empty. The dialogue is the original text.",
            "Empty dialogue lines in the source became %r for text and %r for a label." %
            (EMPTY_LINE_TEXT, CONTINUE_LABEL),
            "A line that told the player to press a key - 'M' for the original's map, "
            "'I' for its inventory - loses the sentence that says so: the play has no "
            "map screen and no inventory screen, and neither key. The author's own "
            "words in the line stand.",
            "Where the whole of a line was an instruction for the machine the original "
            "ran on, the line goes entire and every way to it is closed over it. Four "
            "go: Sebastian's three steps, which are to put your weapons in your weapon "
            "slot, to right-click what you mean to fight, and to right-click again to "
            "cast on it; and the one line of the conversation that taught the "
            "original's own way of speaking to people ('Here is how you speak to "
            "people: you can click on them using the Left Mouse button, or Right "
            "Click on them and find the \"Talk\" option.'), which was that "
            "conversation's only line, so the conversation goes with it. What is left "
            "of Sebastian's lesson is his own, and is the why of it: knowing how to "
            "defend yourself is worth knowing. This play has no inventory screen, no "
            "right-click menu and no mouse, so a line about them teaches a player of "
            "it nothing; the run names every line that went, and what went is in the "
            "source.",
            "The play's own lesson, standing in Trinculo's mouth where the author "
            "taught the original's keys, is this tool's writing and not the author's. "
            "It is the whole of how this play is played - the two keys and nothing "
            "else, the ways on and the people written under what a place says of "
            "itself, what a fight offers a turn, and the row of the game's own buttons "
            "along the top - and the run lists all four of its entries.",
            "A word the author misspelt, and a comma he left where a full stop belongs, "
            "are mended, and a line break he left in the middle of a sentence is closed "
            "for the same reason - this play wraps a line itself, so a break inside one "
            "is his editor's window rather than a line he chose. What he wrote is in the "
            "source; the run counts what was mended.",
            "What the original placed is placed here: the chests and bags an area holds, "
            "with what is inside them, the scenery the author made something of - wrote "
            "words about or gave a verb to - and the people standing in it. A thing's "
            "verbs are the toolset's own boxes rather than the author's prose, so a "
            "converted use carries no words, and a room offers the verb all the same. "
            "Every blueprint "
            "anything was placed from is defined here too, including the stock NWN ones "
            "the module does not ship, whose ids are the source's own resrefs and whose "
            "records carry only what the source says about them.",
            "A thing the source put inside something carries no box of its own, so one "
            "kind of thing is given the verb it is: a potion is drunk, its resref being "
            "the whole of what NWN's stock palette says about it. Drinking it is its last "
            "- the potion is gone when it goes down - and what it does is not written, "
            "because how much a potion heals is in NWN's data files and not in this module.",
            "The people are placed the same way and read the same way: an occupant names "
            "the creature definition it was placed from. The creatures section holds what "
            "this module's own blueprints say about a person, and a stock blueprint "
            "anything places. A blueprint the module ships that nothing reaches - no "
            "area places it, no action brings it in, no lock asks for it, no room holds "
            "what it makes - is left out, because nothing in play can meet it; leaving it "
            "in was this tool's earlier reading, and what it left out is named in the "
            "run.",
            "A person the module placed in a faction that means a fight carries a `fight` "
            "block: the play's capability scores, restated from the abilities the module "
            "gave them, and the play's hit points, which are this tool's number rather "
            "than the source's - the source's are a party's fight and the play's sheet is "
            "worth about forty. The source's own numbers ride beside them in "
            "`as_written`. A fight is offered where the person stands, and is an option "
            "because a module asks before it starts one.",
            "What the source showed and never wrote down - a punch thrown, someone "
            "walking off along the shore - is said in this tool's words, in a space "
            "between the line that caused it and the line that answers it. Where such a "
            "walk left the walker is carried beside the words as a `MovePerson`, and, "
            "where the line the player chose by says they went along, the play is "
            "carried there with them: the walk off the kelp shore is a walk to The "
            "beach, which is what every one of the source's own scripts calls the "
            "waypoint it names (`oBeachWP`), and where this module's own boat trips "
            "land - WP_boatTeleportDest and WP_boatTeleportNPC stand there. That the "
            "play travels too is this tool's reading of the author's words and not of "
            "his script, which moves Trinculo alone.",
            "A conversation is a record of its own rather than a run of spaces: the "
            "conversations section holds one definition per dialogue, its lines and "
            "their replies. A choice that starts one names the conversation and the "
            "entry it opens on, and the game lays the entries into the spaces of the "
            "location that offers it, so a talk plays as a run of spaces while the "
            "document holds it as a dialogue.",
            "A reply with no follow-up line ends the talk, and the game takes the "
            "player back to the space it was entered from: the original's engine "
            "closed the dialogue and said nothing, and a reply that leads nowhere "
            "reads as the way out ('Farewell.', 'Say nothing more.').",
        ] + notes_of_the_tool,
        "regions": [{"name": region_display,
                     "description": "The island of the Phase 1 Neverwinter Nights adventure.",
                     "locations": locations}],
        "items": {"item_definitions": definitions},
        "creatures": {"creature_definitions": creature_definitions},
        "conversations": {"conversation_definitions": conversation_definitions},
    }
    # One person the source built twice is made one person here, placed once and
    # moved (ONE_PERSON, _one_person), before the definitions are pruned because
    # the later placement's moved record keeps the creature it was built from.
    # Its note joins the module's own here rather than in notes_of_the_tool,
    # which is built before there is a document to read the pairs off.
    _one_person(doc, report)
    if report["one_person"]:
        doc["_notes"].append(
            "A tag names one person across this module, so a person stands in one "
            "place and the module moves them (the schema's q10, decided 2026-12-31). "
            "The original built three of them twice, as two independent objects in two "
            "areas: for two pairs the source's own scripts name the island's object - "
            "the kelp shore's TRINCULO is moved to the beach, the camp's NPC_Stephano "
            "out of the module - while the King's pair no script ties, KingAlanso being "
            "the same man as the ship's King Alonso. This run read each pair as one "
            "person: %s. What is here is the first placement, carrying the conversation "
            "the later one states, and the move is this tool's reading of the two names, "
            "not the source's statement." %
            "; ".join(report["one_person"]))
    # Last, because it is the document that says what it reaches: a shipped
    # blueprint nothing places and nothing names goes, and the run says which
    # (_prune_to_what_is_named, and the decision stated there). The run's own
    # counts of definitions are taken off the pruned document by that pass.
    _prune_to_what_is_named(doc, report)
    return doc, report


# ---------------------------------------------------------------- checking

def _check_placements(owner, path, definition_ids, errors):
    """A space's placements, and an occupant's, against the items section.

    Returns how many name a definition the document does not hold. That is not an
    error at this level - the item schema lets a placement name a definition the
    module does not define, and a hand-edited document may well do it - but a
    module is meant to be self-contained, so the count travels back to the caller
    and check_module reports it as a caveat. The converter's own output holds
    none: _catalogue defines every blueprint any placement names.
    """
    unheld = 0
    for key in ("provisions", "contents"):
        placements = owner.get(key)
        if placements is None:
            continue
        if not isinstance(placements, list):
            errors.append("%s.%s: not an array" % (path, key))
            continue
        for i, placement in enumerate(placements):
            place = "%s.%s[%d]" % (path, key, i)
            if not isinstance(placement, dict):
                errors.append(place + ": not an object")
                continue
            identifier = placement.get("id")
            if not isinstance(identifier, str) or not identifier:
                errors.append(place + ".id: missing or not a non-empty string")
            elif identifier not in definition_ids:
                unheld += 1
            if "quantity" in placement and not isinstance(placement["quantity"], int):
                errors.append(place + ".quantity: not an int")
            unheld += _check_placements(placement, place, definition_ids, errors)
    return unheld


def _check_requires(requires, path, errors):
    """What an option, a reply or an action asks of the play-through, in shape.

    All three are optional and one stating nothing is offered - or run - always.
    The two a condition is made of are asked together or not at all: a `flag`
    with nothing to compare it to would be a condition the reader has to invent
    an answer for. A flag is the play-through's own, set as it goes, so nothing
    here asks the module to define one.

    The same question asked several times is `flags`, a list of those tests of
    which every one must hold - one condition, stating the whole of a state
    rather than one opening being ranked above another. A condition written both
    ways at once is refused: the reader would have two answers to the same
    question, and no rule for which of them is the condition.

    `visited` is the one test that is not the play-through's flags: whether this
    space had been shown before the arrival being run. It is what makes an
    arrival happen once - `{"visited": false}` - or only afterwards, and it is a
    bool because the question has two answers (Game._requires_holds).
    """
    if not isinstance(requires, dict):
        errors.append(path + ": not an object")
        return
    if "occupant" in requires:
        if not isinstance(requires["occupant"], str) or not requires["occupant"]:
            errors.append(path + ".occupant: not a non-empty string")
    if "visited" in requires and not isinstance(requires["visited"], bool):
        errors.append(path + ".visited: not a bool")
    if ("flag" in requires) != ("is" in requires):
        errors.append(path + ": flag and is are asked together or not at all")
        return
    if "flag" in requires and "flags" in requires:
        errors.append(path + ": flags is the several-test spelling of flag and is")
        return
    if "flags" in requires:
        if not isinstance(requires["flags"], list) or not requires["flags"]:
            errors.append(path + ".flags: not a non-empty list of flag and is")
            return
        for at, test in enumerate(requires["flags"]):
            _check_flag_test(test, "%s.flags[%d]" % (path, at), errors)
        return
    if "flag" in requires:
        _check_flag_test(requires, path, errors)


def _check_flag_test(test, path, errors):
    """One flag question: the flag's name and the number it must hold."""
    if not isinstance(test, dict):
        errors.append(path + ": not an object")
        return
    if ("flag" in test) != ("is" in test):
        errors.append(path + ": flag and is are asked together or not at all")
        return
    if not isinstance(test["flag"], str) or not test["flag"]:
        errors.append(path + ".flag: not a non-empty string")
    value = test["is"]
    if isinstance(value, bool) or not isinstance(value, (int, float)):
        errors.append(path + ".is: not a number")
    elif int(value) != value:                      # a flag is a whole number
        errors.append(path + ".is: not a whole number")


def _check_action(action, params, options, path, errors, options_at=""):
    """The checks the game indexes into before it knows the counts, so a module
    that would run out of parameters or options is refused here rather than in
    the middle of play (ModuleDocument.gd, _check_action).

    ShowText and ChangeLocation are checked against what the game needs to find:
    the action itself is the game's own words, and a space stating none is not
    one the game dispatches. The four the play-through's own state is changed
    by are: SetFlag names a flag and the number to give it, MovePerson names the
    person and then either nothing (they are out of the module) or the region,
    location and space they are standing in now, KillPerson the one person it
    takes away, and DamagePlayer the one number of hit points it spends.
    GiveThing names the one definition the play comes to carry. The two
    a person is met by are the same shape: SpawnPerson names the person and the
    definition they are made from, and StartConversation the conversation and the
    entry it begins on, which is where a "Talk to ..." choice leads as well.

    `options_at` is where the options of this action's own space are, which is
    not the same place as the action: an entry's actions are written inside the
    entry, and the options the game counts belong to the entry as well, so the
    caller passes where its options are. A space's are its own, and the default
    is then right.
    """
    if not isinstance(action, str):
        return
    if action == "TestAbilityCheck" and isinstance(params, list) and len(params) < 2:
        errors.append(path + ".action_params: TestAbilityCheck requires 2 parameters")
    elif action == "AbilityCheck_Conditional":
        if isinstance(params, list) and len(params) < 2:
            errors.append(path + ".action_params: AbilityCheck_Conditional requires 2 parameters")
        if isinstance(options, list) and len(options) < 2:
            errors.append((options_at or path) +
                          ".options: AbilityCheck_Conditional requires 2 options")
    elif action == "SetFlag":
        if not isinstance(params, list) or len(params) != 2:
            errors.append(path + ".action_params: SetFlag requires 2 parameters")
        elif not _is_whole_number(params[1]):
            errors.append(path + ".action_params[1]: SetFlag needs a whole number")
    elif action == "MovePerson":
        if not isinstance(params, list) or len(params) not in (1, 4):
            errors.append(path +
                ".action_params: MovePerson requires 1 parameter (and the person "
                "leaves) or 4 (region, location and space they move to)")
        else:
            for i, param in enumerate(params):
                if not isinstance(param, str) or not param:
                    errors.append(path + ".action_params[%d]: not a non-empty string" % i)
    elif action == "KillPerson":
        if not isinstance(params, list) or len(params) != 1:
            errors.append(path + ".action_params: KillPerson requires 1 parameter (the person)")
        elif not isinstance(params[0], str) or not params[0]:
            errors.append(path + ".action_params[0]: not a non-empty string")
    elif action == "DamagePlayer":
        if not isinstance(params, list) or len(params) != 1:
            errors.append(path + ".action_params: DamagePlayer requires 1 parameter "
                                 "(how many hit points)")
        elif not _is_whole_number(params[0]):
            errors.append(path + ".action_params[0]: not a number of hit points")
        elif int(float(str(params[0]).strip())) < 0:
            errors.append(path + ".action_params[0]: a wound is 0 hit points or more")
    elif action == "GiveThing":
        if not isinstance(params, list) or len(params) != 1:
            errors.append(path + ".action_params: GiveThing requires 1 parameter "
                                 "(the thing's definition)")
        elif not isinstance(params[0], str) or not params[0]:
            errors.append(path + ".action_params[0]: not a non-empty string")
    elif action in ("SpawnPerson", "StartConversation"):
        if not isinstance(params, list) or len(params) != 2:
            errors.append(path + ".action_params: %s requires 2 parameters (%s)"
                          % (action, "the person and the definition"
                             if action == "SpawnPerson"
                             else "the conversation and its entry"))
        else:
            for i, param in enumerate(params):
                if not isinstance(param, str) or not param:
                    errors.append(path + ".action_params[%d]: not a non-empty string" % i)


def _check_actions(record, path, options, errors, required, options_at=""):
    """What a record's arrival effects are, in shape.

    The mirror of ModuleDocument._validate_actions. A space and an entry both
    state what happens as they are reached, and both state it the same way:
    `actions`, an ordered list of one verb and its parameters, each element of
    which may carry the condition a choice carries. Every module written before
    the list existed states the singular `action` and `action_params` instead,
    which is read as a one-element list with no condition, and a record stating
    both spellings at once is refused: the reader would have two accounts of what
    arriving does and no rule for which of them runs.

    `required` is whether the record has to state an action at all. A space does
    - the game dispatches on the verb, and a space stating none would do nothing
    and say nothing - and an entry need not: one stating none says its words and
    nothing else, which is what ShowText is (ModuleDocument._build_entry_space).
    Its parameters are read all the same, because they are still a shape the game
    would have to make sense of.

    `options_at` is where the options this action is checked against are: a
    space's are its own, and an entry's are written beside its actions, so the
    caller passes where its options are.
    """
    if "actions" in record:
        if "action" in record or "action_params" in record:
            errors.append(path + ": actions is the list spelling of action and action_params")
            return
        listed = record["actions"]
        if not isinstance(listed, list):
            errors.append(path + ".actions: not an array")
            return
        for a, element in enumerate(listed):
            at = "%s.actions[%d]" % (path, a)
            if not isinstance(element, dict):
                errors.append(at + ": not an object")
                continue
            verb = element.get("action")
            if not isinstance(verb, str) or not verb:
                errors.append(at + ".action: missing or not a non-empty string")
                continue
            params = element.get("action_params", [])
            if not isinstance(params, list):
                errors.append(at + ".action_params: not an array")
            else:
                for i, param in enumerate(params):
                    if not isinstance(param, str):
                        errors.append(at + ".action_params[%d]: not a string" % i)
            if "requires" in element:
                _check_requires(element["requires"], at + ".requires", errors)
            _check_action(verb, params, options, at, errors, options_at or path)
        return
    if "action" not in record and not required:
        if "action_params" not in record:
            return
        lone = record["action_params"]
        if not isinstance(lone, list):
            errors.append(path + ".action_params: not an array")
        else:
            for i, param in enumerate(lone):
                if not isinstance(param, str):
                    errors.append(path + ".action_params[%d]: not a string" % i)
        return
    action = record.get("action")
    if not isinstance(action, str) or not action:
        errors.append(path + ".action: not a non-empty string")
    params = record.get("action_params")
    if not isinstance(params, list):
        # A space's parameters are what its action runs on and are required of
        # it; an entry's are read only where it states any. Both are refused,
        # each in its own words - the two records have always said it so.
        if required:
            errors.append(path + ".action_params: missing or not an array")
        else:
            errors.append(path + ".action_params: not an array")
    else:
        for i, param in enumerate(params):
            if not isinstance(param, str):
                errors.append(path + ".action_params[%d]: not a string" % i)
    _check_action(action, params, options, path, errors, options_at or path)


def _is_whole_number(text):
    """Whether a parameter states a whole number, which the game reads a flag as.

    A parameter is a string in the document (the schema), but a number is what
    the game keeps, and "1.5" is a flag this game has no answer for.
    """
    try:
        number = float(str(text).strip())
        return int(number) == number
    except (TypeError, ValueError, OverflowError):
        return False


def entry_space_name(resref, identifier):
    """The name the game builds for one entry of a conversation: the resref and
    the entry's own id together, which is what the space it is played as is called.

    The two projects each keep this rule for themselves - the game's loader
    (gamePlay/ModuleDocument.gd) and the toolset (Conversations.gd) - and this is
    the third copy, so that a document this tool writes is judged by the names the
    game will give it rather than by the ids alone.
    """
    return "%s_%s" % (resref, identifier)


def _check_conversations(doc, space_ids, errors):
    """The conversations section: a definition per dialogue and its entries.

    Returns {resref: set of entry ids}. Every entry becomes a space when the
    module is built, named for its conversation and its own id together, so that
    name may not be a space's, another entry's, or another conversation's entry;
    and a reply's goto names an entry of the same conversation, or a space of the
    module - the same where a room's choice may name, which is how a line whose
    words take the player along with somebody carries the play there. The section
    is optional, like the creatures one: a document written before it existed
    carries none.
    """
    entry_ids = {}
    if "conversations" not in doc:
        return entry_ids
    section = doc["conversations"]
    if not isinstance(section, dict):
        errors.append("conversations: not an object")
        return entry_ids
    listed = section.get("conversation_definitions")
    if not isinstance(listed, list):
        errors.append("conversations.conversation_definitions: missing or not an array")
        return entry_ids
    # Every entry's played name first, so a duplicate can be told which
    # conversation it already belongs to.
    owners = {}
    for definition in listed:
        if not isinstance(definition, dict):
            continue
        resref = str(definition.get("id", ""))
        for entry in definition.get("entries") or []:
            if isinstance(entry, dict):
                identifier = str(entry.get("id", ""))
                name = entry_space_name(resref, identifier)
                if identifier and name not in owners:
                    owners[name] = resref
    known = {}
    for d, definition in enumerate(listed):
        path = "conversations.conversation_definitions[%d]" % d
        if not isinstance(definition, dict):
            errors.append(path + ": not an object")
            continue
        resref = definition.get("id")
        if not isinstance(resref, str) or not resref:
            errors.append(path + ".id: missing or not a non-empty string")
            resref = ""
        elif resref in known:
            errors.append(path + ".id: duplicate conversation id '%s'" % resref)
        else:
            known[resref] = True
        entries = definition.get("entries")
        if not isinstance(entries, list):
            errors.append(path + ".entries: missing or not an array")
            continue
        entry_ids[resref] = _check_entries(entries, path + ".entries", resref,
                                           space_ids, owners, errors)
    return entry_ids


def _check_entries(entries, path, resref, space_ids, owners, errors):
    """One conversation's entries, and the replies of each. Returns the entry ids
    the conversation holds, which its own replies may lead to."""
    ids, reached, held = {}, {}, set()
    for entry in entries:
        if isinstance(entry, dict):
            identifier = str(entry.get("id", ""))
            if identifier:
                reached[identifier] = True
    for e, entry in enumerate(entries):
        epath = "%s[%d]" % (path, e)
        if not isinstance(entry, dict):
            errors.append(epath + ": not an object")
            continue
        identifier = entry.get("id")
        if not isinstance(identifier, str) or not identifier:
            errors.append(epath + ".id: missing or not a non-empty string")
        elif identifier in ids:
            errors.append(epath + ".id: duplicate entry id '%s'" % identifier)
        else:
            # The id is the conversation's own; what may not be shared is the name
            # the game builds from it and the resref.
            name = entry_space_name(resref, identifier)
            if name in space_ids:
                errors.append(epath + ".id: '%s' is already a space id" % name)
            elif name in owners and owners[name] != resref:
                errors.append(epath + ".id: '%s' is already another conversation's entry"
                              % name)
            else:
                ids[identifier] = True
                held.add(identifier)
        if "text" in entry and not isinstance(entry["text"], str):
            errors.append(epath + ".text: not a string")
        options = entry.get("options")
        if not isinstance(options, list):
            errors.append(epath + ".options: missing or not an array")
            continue
        for o, option in enumerate(options):
            _check_reply(option, "%s.options[%d]" % (epath, o), reached, space_ids,
                         errors)
        # An entry states its effects the way a space does, and need not state
        # any: one that states none says its words and nothing else. The options
        # an ability check counts are the entry's own, which is where they are.
        _check_actions(entry, epath, options, errors, False, epath)
    return held


def _check_reply(option, path, reached, space_ids, errors):
    """One reply of an entry: what it says, whether it leads anywhere, and what it
    asks. An absent goto is the way out of the talk; a goto names an entry of the
    same conversation, or a space of the module, which the play then travels to."""
    if not isinstance(option, dict):
        errors.append(path + ": not an object")
        return
    label = option.get("label")
    if not isinstance(label, str) or not label:
        errors.append(path + ".label: missing or not a non-empty string")
    if "goto" in option:
        goto = option["goto"]
        if not isinstance(goto, str) or not goto:
            errors.append(path + ".goto: not a non-empty string")
        elif goto not in reached and goto not in space_ids:
            errors.append(path + ".goto: names no entry of this conversation and no"
                          " space of this module '%s'" % goto)
    if "requires" in option:
        _check_requires(option["requires"], path + ".requires", errors)


def check_module(doc):
    """The rules gamePlay/ModuleDocument.gd enforces, so a bad document fails
    here rather than in the middle of play.

    Returns (errors, caveats). Errors are what the game would refuse. Caveats
    pass validation but will misbehave at runtime - the important one being a
    goto that names a space in another location: the document validator keeps a
    single ids dict across the whole module and accepts it, but at play time
    Game.get_node_by_name() searches only the current location's spaces and
    silently falls back to that location's first space. A placement naming a
    definition the items do not hold is a caveat too: the item schema allows it,
    the game does not act on a placement yet, and the converter defines every
    blueprint it references, so one here means a document written or edited
    outside the run. An occupant naming a creature definition the creatures
    section does not hold is the same caveat on the people side, and the section
    itself is optional: a document written before it existed carries none. Two
    placements under one tag is an error: a tag names one person across the module
    (ModuleSchemas.md §7 q10), who stands in one place and is moved by MovePerson. The
    conversations section is optional the same way; a space's choice states one
    of a goto or a conversation with an optional entry, and inside a
    conversation's own entries a reply with no goto is the way out of the talk,
    not a missing destination.
    """
    errors, caveats = [], []
    if not isinstance(doc, dict):
        return ["the document is not an object"], []
    for key in ("version", "module", "system", "regions", "items"):
        if key not in doc:
            errors.append("%s: missing" % key)

    ids = {}                 # space id -> "region/location" that holds it, globally
    people = {}              # person tag -> "region/location", a tag naming one person
    gotos = []               # (path, goto)
    talks = []               # (path, conversation, entry) a space's choice names
    offered = {}             # conversation id -> location key, to keep it in one
    starts = []
    unheld = 0               # placements naming a definition the items do not hold
    unheld_creatures = 0     # ... or the creatures section does not hold

    def check_section(section, key, label, required=True):
        """One definitions section: every record has one id and no two share it.

        Its records are the subschema's (ItemSchemas.md, and the creatures
        section beside it); what is checked here is the part a placement depends
        on, that a definition can be named by exactly one id. `creatures` is not
        required yet - the transformed Module_Demo_003_Loc.json carries none, and
        a module with no people in it writes none - while `items` is, because
        every module has a catalogue even when it is empty.
        """
        holder = doc.get(section)
        if not isinstance(holder, dict):
            if required:
                errors.append(section + ": missing or not an object")
            return set()
        records = holder.get(key)
        if not isinstance(records, list):
            if required:
                errors.append("%s.%s: missing or not an array" % (section, key))
            return set()
        found = set()
        for i, record in enumerate(records):
            path = "%s.%s[%d]" % (section, key, i)
            if not isinstance(record, dict):
                errors.append(path + ": not an object")
                continue
            identifier = record.get("id")
            if not isinstance(identifier, str) or not identifier:
                errors.append(path + ".id: missing or not a non-empty string")
            elif identifier in found:
                errors.append("%s.id: duplicate %s id '%s'" % (path, label, identifier))
            else:
                found.add(identifier)
        return found

    definition_ids = check_section("items", "item_definitions", "definition")
    creature_ids = check_section("creatures", "creature_definitions", "creature",
                                 required=False)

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
                if not isinstance(sp.get("text"), str):
                    errors.append(spl + ".text: missing or not a string")
                if sp.get("start"):
                    starts.append(sid or spl)
                unheld += _check_placements(sp, spl, definition_ids, errors)
                occupants = sp.get("occupants")
                if occupants is not None:
                    if not isinstance(occupants, list):
                        errors.append(spl + ".occupants: not an array")
                    else:
                        for p_i, person in enumerate(occupants):
                            pp = "%s.occupants[%d]" % (spl, p_i)
                            if not isinstance(person, dict):
                                errors.append(pp + ": not an object")
                                continue
                            if not isinstance(person.get("id"), str) or not person["id"]:
                                errors.append(pp + ".id: missing or not a non-empty string")
                            elif person["id"] in people:
                                # A tag names one person (ModuleSchemas.md §7 q10):
                                # a person stands in one place and is moved, so two
                                # placements under one tag are two people under one
                                # name. The toolset's validator refuses it in the
                                # same words; the game's does not yet, which is a
                                # game-side gap this check is ahead of.
                                errors.append("%s.id: duplicate person id '%s' (already in %s)"
                                              % (pp, person["id"], people[person["id"]]))
                            else:
                                people[person["id"]] = sid if isinstance(sid, str) and sid \
                                    else loc_key
                            # The definition the person was placed from, written
                            # whether or not the creatures section holds it: a
                            # stock blueprint this module does not ship is a
                            # reference it cannot resolve, the same as a stock gem.
                            creature = person.get("creature")
                            if creature is not None:
                                if not isinstance(creature, str) or not creature:
                                    errors.append(pp + ".creature: not a non-empty string")
                                elif creature not in creature_ids:
                                    unheld_creatures += 1
                            for field in ("name", "conversation"):
                                if field in person and not isinstance(person[field], str):
                                    errors.append("%s.%s: not a string" % (pp, field))
                            unheld += _check_placements(person, pp, definition_ids, errors)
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
                    # A choice leads to a space or into a conversation, never
                    # both: a row carrying both would leave the reader to pick.
                    if "goto" in o and "conversation" in o:
                        errors.append(op + ": states both goto and conversation")
                    elif "conversation" in o:
                        # The entries are expanded into the location that offers
                        # the conversation, so it may be offered from one only.
                        conversation = o["conversation"]
                        if not isinstance(conversation, str) or not conversation:
                            errors.append(op + ".conversation: missing or not a non-empty string")
                            continue
                        entry = o.get("entry", "")
                        if "entry" in o and (not isinstance(entry, str) or not entry):
                            errors.append(op + ".entry: missing or not a non-empty string")
                            entry = ""
                        talks.append((op, conversation, entry))
                        # A conversation may be offered from more than one
                        # location - a person a script sends into another area
                        # is spoken to where they arrive - and each of those
                        # rooms holds its own copy of the talk's entries, named
                        # so that no two copies share an id
                        # (ModuleDocument._build_location). Only the first room
                        # is recorded, for the report.
                        if conversation not in offered:
                            offered[conversation] = loc_key
                    elif not isinstance(o.get("goto"), str) or not o["goto"]:
                        errors.append(op + ".goto: missing or not a non-empty string")
                    else:
                        gotos.append((op, o["goto"]))
                    if "entry" in o and "conversation" not in o:
                        errors.append(op + ".entry: named without a conversation")
                    if "requires" in o:
                        _check_requires(o["requires"], op + ".requires", errors)
                # A space states what arriving does, and has to state something:
                # the game dispatches on the verb (ModuleDocument._validate_actions).
                _check_actions(sp, spl, opts, errors, True)

    # The conversations, and the choices that start one: read after the spaces,
    # since an entry may not take a space's id and a choice may name an entry.
    entry_ids = _check_conversations(doc, ids, errors)
    for path, conversation, entry in talks:
        if conversation not in entry_ids:
            errors.append(path + ".conversation: names no conversation in this module")
            continue
        if entry:
            if entry not in entry_ids[conversation]:
                errors.append(path + ".entry: names no entry of conversation '%s'"
                              % conversation)
        elif not entry_ids[conversation]:
            errors.append(path + ".conversation: opens a conversation with no entries")

    # A choice names a space anywhere in the module: a goto into another
    # location is the way between places, and the game carries the player there.
    for path, goto in gotos:
        if goto not in ids:
            errors.append("%s.goto: unknown space '%s'" % (path, goto))

    if not starts:
        errors.append("no space is marked start, so the module cannot open")
    if len(starts) > 1:
        caveats.append("%d spaces are marked start (%s); the module opens at the first found"
                       % (len(starts), ", ".join(str(s) for s in starts)))
    if unheld:
        caveats.append("%d placement(s) name a definition the items section does not hold: "
                       "a module is self-contained, so this document names a blueprint "
                       "nothing in it defines" % unheld)
    if unheld_creatures:
        caveats.append("%d occupant(s) name a creature definition the creatures section "
                       "does not hold: a module is self-contained, so this document "
                       "names a blueprint nothing in it defines" % unheld_creatures)

    # ChangeLocation's parameters must name a real region, location and space.
    # Read from the arrival list, and from the singular spelling a module written
    # before the list existed states, which the game reads as a one-element list
    # (ModuleDocument._build_actions): a place named by either is a place the game
    # will look for, and the two are the same check.
    by_region = {r.get("name", "").upper(): r for r in doc.get("regions", [])
                 if isinstance(r, dict)}
    for r_i, region in enumerate(doc.get("regions", [])):
        if not isinstance(region, dict):
            continue
        for l_i, loc in enumerate(region.get("locations", [])):
            if not isinstance(loc, dict):
                continue
            for s_i, sp in enumerate(loc.get("spaces", [])):
                if not isinstance(sp, dict):
                    continue
                spl = "regions[%d].locations[%d].spaces[%d]" % (r_i, l_i, s_i)
                for at, action, params in _actions_of(sp, spl):
                    if action != "ChangeLocation":
                        continue
                    if len(params) != 3:
                        errors.append(at + ".action_params: ChangeLocation requires 3 parameters")
                        continue
                    reg = by_region.get(str(params[0]).upper())
                    if reg is None:
                        errors.append(at + ": region '%s' does not exist" % params[0])
                        continue
                    target = None
                    for l2 in reg.get("locations", []):
                        if isinstance(l2, dict) and l2.get("name", "").upper() == str(params[1]).upper():
                            target = l2
                    if target is None:
                        errors.append(at + ": location '%s' is not in region '%s'"
                                      % (params[1], params[0]))
                        continue
                    if not any(isinstance(s2, dict) and s2.get("id", "").upper() == str(params[2]).upper()
                               for s2 in target.get("spaces", [])):
                        errors.append(at + ": space '%s' is not in '%s'" % (params[2], params[1]))
    return errors, caveats


def _actions_of(record, path):
    """A record's arrival effects as [(where to say it, verb, parameters)].

    The list spelling, or the singular one read as a one-element list with no
    condition - which is what the game does with a module written before the
    list existed (ModuleDocument._build_actions). `path` is where the record is,
    and the first element of each triple is where that action's own fields are:
    inside the list, or on the record itself for the older spelling.
    """
    listed = record.get("actions")
    if isinstance(listed, list):
        return [("%s.actions[%d]" % (path, i), str(a.get("action", "")),
                 a.get("action_params") if isinstance(a.get("action_params"), list) else [])
                for i, a in enumerate(listed) if isinstance(a, dict)]
    if "action" in record:
        params = record.get("action_params")
        return [(path, str(record.get("action", "")), params if isinstance(params, list) else [])]
    return []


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
    ap.add_argument("--text", default=DEFAULT_AREA_TEXT,
                    help="hand-written area text to prefer over what the module says "
                         "(default: %(default)s)")
    ap.add_argument("--item-text", default=DEFAULT_ITEM_TEXT,
                    help="words this tool writes for the things the module describes "
                         "with nothing (default: %(default)s)")
    args = ap.parse_args(argv)

    resources = erf_resources(args.source)
    kinds = Counter(m for _r, m, _d in resources)
    area_text = read_sidecar(args.text, "areas", "an area")
    item_text = read_sidecar(args.item_text, "items", "a thing")
    doc, report = build_module(args.source, args.module_id, args.system, args.region,
                               resources, area_text, item_text)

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
    print("  opens at: %s   door links: %d (%d onto the same area, %d unresolved)"
          % (report["entry_area"], report["door_links"],
             report["self_links"], len(report["unresolved_links"])))
    print("  areas walkable from the entry: %d of %d%s" % (
        report["reachable_areas"], len(report["areas"]),
        "; unreachable: " + ", ".join(report["unreachable_areas"])
        if report["unreachable_areas"] else ""))
    print("  conversations placed in an area: %d   never placed by the source: %d%s" % (
        len(report["placed_conversations"]), len(report["unplaced_conversations"]),
        " (" + ", ".join(report["unplaced_conversations"]) + ")"
        if report["unplaced_conversations"] else ""))
    print("  substituted: %d empty lines, %d empty labels"
          % (report["empty_entry_texts"], report["empty_reply_labels"]))
    if report["key_hints_dropped"]:
        print("  lines the source told the player to press a key in, dropped "
              "because this play has no such key: %d" % report["key_hints_dropped"])
    if report["typos_mended"]:
        print("  lines mended where the source misspelt a word or left a comma "
              "for a full stop: %d" % report["typos_mended"])
    if report["breaks_closed"]:
        print("  line breaks the source left inside a sentence, closed because "
              "this play wraps the line itself: %d" % report["breaks_closed"])
    for line in report["lines_the_play_has_not"]:
        print("  a line that taught the original's own machine, gone whole: %s" % line)
    for line in report["lines_the_play_has_not_refused"]:
        print("  a line that taught the original's own machine, left standing: %s" % line)
    for resref in sorted(report["conversations_the_play_has_not"]):
        print("  a conversation left with nothing the play has, gone with its "
              "line: %s" % resref)
    for line in report["lessons_the_play_teaches"]:
        print("  the lesson this play teaches, written by this tool: %s" % line)
    for line in report["lessons_nowhere_to_stand"]:
        print("  a lesson this play would teach, with nowhere to stand: %s" % line)
    if report["conversations_with_things"]:
        print("  conversations carried by a thing rather than a person: %d (%s)"
              % (len(report["conversations_with_things"]),
                 ", ".join(report["conversations_with_things"])))
    if report["conversations_nothing_starts"]:
        print("  conversations a thing carries that no script on it starts, so not "
              "offered - left to the conversations nothing carries: %d (%s)"
              % (len(report["conversations_nothing_starts"]),
                 "; ".join(report["conversations_nothing_starts"])))
    if report["spawned_creatures"]:
        print("  creatures the module ships but never places, put where their "
              "blueprint's square says: %d (%s)"
              % (len(report["spawned_creatures"]), ", ".join(report["spawned_creatures"])))
    if report["areas_with_sounds"]:
        print("  areas that place a sound: %s" % ", ".join(report["areas_with_sounds"]))
    if report["silent_creatures"]:
        print("  creatures standing in an area with nothing to say: %d (%s)"
              % (len(report["silent_creatures"]), "; ".join(report["silent_creatures"])))
    if report["nameless_creatures"]:
        print("  creatures an area places with no name of its own, so their definition is "
              "the only word on them: %s" % "; ".join(report["nameless_creatures"]))
    if report["written_area_text"]:
        print("  hand-written area text: %d of %d areas%s" % (
            len(report["written_area_text"]), len(report["areas"]),
            " (" + ", ".join(report["written_area_text"]) + ")"))
    if report["text_for_no_area"]:
        print("  hand-written text names no area of this module: %s"
              % ", ".join(report["text_for_no_area"]))
    print("  exits offered as a door, where the module's own words name one: %d of %d"
          % (report["exits_through_a_door"], report["door_links"]))
    if report["exits_with_a_way_out_on_an_edge"]:
        print("  exits whose way out stands against an edge of the room left behind: %d"
              % report["exits_with_a_way_out_on_an_edge"])
    if report["exits_without_a_direction"]:
        print("  exits with no direction to give (a way out in the middle of its room, and "
              "an area off the author's map): %d" % report["exits_without_a_direction"])
    if report["exits_the_edge_calls_otherwise"]:
        print("  exits where the edge the way out stands on calls the way something else "
              "than the author's own map does, and the map is what wins: %s"
              % "; ".join(report["exits_the_edge_calls_otherwise"]))
        print("      his letters and rows are read as his own names read them, his letters "
              "running west to east and his numbers counting south (MAP_SQUARE); the walls "
              "of his rooms run a quarter turn from that, which is the whole of why the two "
              "disagree on so many")
    if report["ways_that_do_not_line_up"]:
        print("  ways whose two ends disagree with each other, the way out of one room not "
              "leading to the edge facing it in the next: %s"
              % "; ".join(report["ways_that_do_not_line_up"]))
        print("      the author's own placement, not this tool's reading: the way out he built "
              "is on one edge and the place he drops the player on is on another")
    if report["no_way_out"]:
        print("  areas the source gives no way out of, so given one back the way the player "
              "came in: %s" % ", ".join(report["no_way_out"]))
        print("      the source's own exit is a script, and a document runs none: either the "
              "author moved the player himself or, as in the boss arena here, he never wired "
              "the way out at all (a trigger with no destination)")
    if report["flags_from_the_source"]:
        print("  flags a conversation's script sets, written as a SetFlag action: %s"
              % ", ".join("%s = %d" % (name, report["flags_from_the_source"][name])
                          for name in sorted(report["flags_from_the_source"])))
    if report["people_leaving_by_script"]:
        print("  people a conversation's own script takes away, written as a "
              "MovePerson action: %d conversation(s) (%s)"
              % (len(report["people_leaving_by_script"]),
                 "; ".join(sorted(report["people_leaving_by_script"]))))
    if report["people_leaving_unwired"]:
        print("  people the module's own escape scripts take away, where the "
              "conversation names no script and nothing carries them - this tool's "
              "reading of them, written as a MovePerson action: %d conversation(s) (%s)"
              % (len(report["people_leaving_unwired"]),
                 "; ".join(sorted(report["people_leaving_unwired"]))))
    if report["people_killed_by_script"]:
        print("  people a conversation's own script kills, written as a KillPerson "
              "action where the ending would have walked them off: %s"
              % "; ".join(sorted(report["people_killed_by_script"])))
    if report["people_wounded_by_script"]:
        print("  hit points a conversation's own script takes off the player, written "
              "as a DamagePlayer action on the line that deals them: %s"
              % "; ".join(sorted(report["people_wounded_by_script"])))
    if report["departures_a_death_replaced"]:
        print("  endings whose own departure script was left unwritten on a space a "
              "death answers instead: %s"
              % "; ".join(sorted(report["departures_a_death_replaced"])))
    if report["scripts_from_the_table"]:
        print("  conversation scripts this tool read the meaning of, the document "
              "holding no scripts: %s" % ", ".join(sorted(report["scripts_from_the_table"])))
    if report["shown_from_the_table"]:
        print("  scripts whose effect was something a player watched, said in this "
              "tool's words in a space of their own: %s"
              % ", ".join(sorted(report["shown_from_the_table"])))
    if report["fights_offered"]:
        print("  fights the module's own faction table says it means a player to "
              "have, offered where the person stands: %s" % ", ".join(sorted(report["fights_offered"])))
    if report["fight_numbers_written"]:
        print("  fight numbers written onto a creature definition, this tool's hit "
              "points and the source's abilities restated: %s"
              % ", ".join("%s (%s)" % (tpl, FIGHTS[tpl]["hp"])
                          for tpl in sorted(report["fight_numbers_written"])))
    if report["hostile_creatures_without_numbers"]:
        print("  creatures the module placed hostile, with no hit points of this "
              "tool's to fight them with, so left without a fight: %s"
              % ", ".join(sorted(report["hostile_creatures_without_numbers"])))
    if report["creatures_placed_two_ways"]:
        print("  creatures two areas placed with different numbers, the first kept: %s"
              % "; ".join(sorted(report["creatures_placed_two_ways"])))
    if report["guards_not_read"]:
        print("  openings whose state this tool cannot read or write, left opening "
              "where the original lists them first: %s" % "; ".join(report["guards_not_read"]))
    if report["locks_from_the_source"]:
        print("  locks a placement states itself, written as a `carries` condition on "
              "the use that opens it: %s"
              % "; ".join(sorted(report["locks_from_the_source"])))
    if report["locks_without_a_key"]:
        print("  locks naming a key this module does not ship, so no condition could "
              "be written for them: %s" % "; ".join(sorted(report["locks_without_a_key"])))
    if report["locks_two_ways"]:
        print("  things two placements locked with different keys, the definition "
              "left unlocked: %s" % ", ".join(sorted(report["locks_two_ways"])))
    if report["given_by_the_words"]:
        print("  things the author's own words hand over, where no script does - this "
              "tool's reading of the line, written as a GiveThing action: %s"
              % "; ".join(report["given_by_the_words"]))
    if report["conversations_placed_by_the_words"]:
        print("  conversations the author's own words place, where nothing in the "
              "module carries them - offered in the area the scene happens in: %s"
              % "; ".join(sorted(report["conversations_placed_by_the_words"])))
    if report["placed_by_the_words_nowhere"]:
        print("  conversations the words place in an area this module does not hold, "
              "left to the conversations nothing carries: %s"
              % ", ".join(report["placed_by_the_words_nowhere"]))
    if report["openings_never_reached"]:
        print("  openings the original lists below one that asks nothing, which the "
              "engine never reads and this document does not offer: %s"
              % "; ".join(report["openings_never_reached"]))
    if report["scripts_not_read"]:
        print("  scripts on a conversation this tool had no reading for, so nothing "
              "they did is in the document: %d (%s)"
              % (len(report["scripts_not_read"]), ", ".join(sorted(report["scripts_not_read"]))))
    if report["lines_said_on_arrival"]:
        print("  lines a person says as a player arrives, where the author's own "
              "script on them says it and nothing in the document could: %s"
              % "; ".join(sorted(report["lines_said_on_arrival"])))
    if report["creature_scripts_not_read"]:
        print("  scripts on a creature this tool had no reading for, and that are not "
              "NWN's own handlers, so nothing they did is in the document: %d (%s)"
              % (len(report["creature_scripts_not_read"]),
                 ", ".join(sorted(report["creature_scripts_not_read"]))))
    if report["appearances_told"]:
        print("  people the source says more about than a name, its own appearance read "
              "off the placement and put into words: %s"
              % ", ".join("%s (%s)" % (identifier, report["appearances_told"][identifier])
                          for identifier in sorted(report["appearances_told"])))
        print("      a document cannot draw a creature, so the one thing NWN shows and "
              "never says has to be said (APPEARANCES, ModuleSchemas.md §4)")
    if report["end_effects_with_nowhere_to_go"]:
        print("  conversations that can end in a space without ending there, so the "
              "end script has no home: %s"
              % ", ".join(report["end_effects_with_nowhere_to_go"]))
    if report["people_sent_by_script"]:
        print("  people a conversation's own script sends somewhere, written as a "
              "MovePerson action beside whatever else the line does: %d (%s)"
              % (len(report["people_sent_by_script"]),
                 ", ".join(sorted(report["people_sent_by_script"]))))
    if report["walks_the_play_goes_with"]:
        print("  walks the play goes with, since the line the player chose by says "
              "they go too, written as the narration's own way on - this tool's "
              "reading, the source's script moving the person alone: %d (%s)"
              % (len(report["walks_the_play_goes_with"]),
                 ", ".join(sorted(report["walks_the_play_goes_with"]))))
    if report["talks_written_where_a_script_sends_them"]:
        print("  talks offered where a script sends somebody, since a person who is "
              "sent on is not placed in the area they arrive in: %s"
              % "; ".join(sorted(report["talks_written_where_a_script_sends_them"])))
    if report["sent_nowhere_to_be_met"]:
        print("  people a script sends to a place this module does not hold, so no talk "
              "could be offered there: %s" % "; ".join(report["sent_nowhere_to_be_met"]))
    if report["sent_the_module_never_held"]:
        print("  people a script sends that this module never held under that id, so "
              "nobody could be met: %s" % "; ".join(sorted(report["sent_the_module_never_held"])))
    if report["empty_areas"]:
        print("  areas with nothing to do: %s" % ", ".join(report["empty_areas"]))
    if report["renamed_locations"]:
        print("  renamed for uniqueness: %s" % ", ".join(report["renamed_locations"]))
    if report["multi_target_replies"]:
        print("  replies leading to more than one entry: %d" % report["multi_target_replies"])
    if report["unreachable_entries"]:
        print("  entries no reply reaches: %d" % report["unreachable_entries"])
    print("  people in a space: %d   things the original placed: %d" % (
        report["people_placed"], report["placements"]))
    if report["one_person"]:
        print("  placed twice by the source and made one person: %s" %
              "; ".join(report["one_person"]))
    if report["one_person_not_found"]:
        print("  the one-person table found no pair for: %s" %
              "; ".join(report["one_person_not_found"]))
    print("  written as a player's to pick up: %d of them (takeable) - what the source "
          "held inside a chest or a person, where a thing the area placed stands where "
          "it is" % report["takeable"])
    print("  item definitions: %d - %d blueprints the module ships, %d containers it "
          "places, %d things it places as scenery (below), and %d stock blueprints it "
          "defines its own copy of; %d with no name in the source" % (
              report["definitions"], len(report["shipped_blueprints"]), report["containers"],
              len(report["scenery_a_space_holds"]), report["stock_blueprints"],
              report["definitions_without_a_name"]))
    if report["things_dropped_unplaced"]:
        print("  things the module ships which nothing reaches - no room holds it, no "
              "action gives it, no lock asks for it - so left out: %s"
              % ", ".join(report["things_dropped_unplaced"]))
    print("  kinds a player may pick up at all: %d of them (aspects.takeable) - what the "
          "source shipped as an item or held inside something, where a container, a door "
          "or a piece of scenery is a piece of the place" % report["takeable_definitions"])
    if report["economy_carried"]:
        print("  kinds carrying what they are worth (economy): %d - the source's own Cost, "
              "and baseitems.2da's TenthLBS by the source's BaseItem, both as the source's "
              "numbers until #122 settles the currency and the unit"
              % report["economy_carried"])
    if report["costs_two_ways"]:
        print("  blueprints their placements price two different ways, so given no cost "
              "rather than one of them: %s"
              % ", ".join(sorted(report["costs_two_ways"])))
    if report["base_items_two_ways"]:
        print("  blueprints their placements make of two different base items, so given no "
              "weight rather than one of them: %s"
              % ", ".join(sorted(report["base_items_two_ways"])))
    if report["no_weight_for_the_kind"]:
        print("  kinds whose base item this tool has no weight for, so given their cost and "
              "no weight (TENTHS_BY_BASE_ITEM): %s"
              % ", ".join(sorted(report["no_weight_for_the_kind"])))
    if report["named_from_the_table"]:
        print("  named from this tool's names table, the source having no words for them: %d"
              % len(report["named_from_the_table"]))
    if report["container_slots"]:
        print("  containers told how much they hold, the source saying only that a thing is "
              "one: %s"
              % ", ".join("%s: %d" % (identifier, report["container_slots"][identifier])
                          for identifier in sorted(report["container_slots"])))
        print("      the most things any one placement of it holds, or 1 where nothing is "
              "placed in it (ItemSchemas.md, container.slots) - the count the toolset fills "
              "in when it writes a document, so a run no longer drops it")
    if report["definitions_still_unnamed"]:
        print("  things with no name to show, so the game says their id: %s"
              % ", ".join(report["definitions_still_unnamed"]))
    if report["equip_from_the_source"]:
        print("  things the source's own property list makes worth wearing, carried as the "
              "definition's equip aspect: %s"
              % ", ".join(sorted(report["equip_from_the_source"])))
        print("      its armour bonus (itempropdef.2da row %d) as the source states it, "
              "beside the number the game reads: %d percentile points to a point of the "
              "twenty-sided roll a fight makes (ItemSchemas.md #6, #122)"
              % (ARMOUR_BONUS_PROPERTY, POINTS_PER_ROLL_POINT))
    if report["no_word_for_where_it_is_worn"]:
        print("  things worn somewhere the ten words for a place have no word for, so "
              "written with the bonus and without the place: %s"
              % ", ".join(sorted(report["no_word_for_where_it_is_worn"])))
        print("      NWN wears a pair of bracers and a pair of gloves on the arms, and "
              "hand, finger, head, neck, ear, body, back, waist, leg and foot are the "
              "whole vocabulary (ItemSchemas.md #5)")
    if report["words_carried"]:
        print("  things a use of which is a spell, carried from the source's own Cast Spell "
              "property (itempropdef.2da row %d) onto the use: %s"
              % (CAST_SPELL_PROPERTY, ", ".join(sorted(report["words_carried"]))))
        print("      what drinking it feels like is this tool's own words (SAID_BY_SPELL), "
              "the source's line being the base game's; the words are the use's success "
              "message, so a player reads them when the use comes off, not before")
    if report["looks_carried"]:
        print("      and what each looks like, said on the definition and never the "
              "effect, so the drinking is where a player learns what it does "
              "(LOOK_BY_SPELL): %s" % ", ".join(sorted(report["looks_carried"])))
    if report["healing_carried"]:
        print("      the healing ones also carry what they heal, in percentile points of "
              "Health, the one effect this play resolves (HEALING_BY_SPELL, "
              "ItemSchemas.md #4): %s"
              % ", ".join(sorted(report["healing_carried"])))
    if report["casts_two_ways"]:
        print("  things placed more than once whose spells disagree, so given neither "
              "effect nor words: %s"
              % ", ".join(sorted(report["casts_two_ways"])))
    if report["casts_with_no_use"]:
        print("  things that cast but state no one use to put it on, so given neither "
              "effect nor words: %s"
              % ", ".join(sorted(report["casts_with_no_use"])))
    if report["equip_two_ways"]:
        print("  things placed more than once whose armour bonuses disagree, so defined "
              "without the aspect rather than with one of them: %s"
              % ", ".join(sorted(report["equip_two_ways"])))
    if report["breakable_from_the_source"]:
        print("  things the area states hit points and hardness for, carried as the "
              "definition's breakable aspect: %s"
              % ", ".join(sorted(report["breakable_from_the_source"])))
        print("      the source's own numbers, which a bash takes the damage off - "
              "hardness first, then hit points - and the author's to change; nothing "
              "reads them at play yet (#128)")
    if report["breakable_two_ways"]:
        print("  things placed more than once whose hit points or hardness disagree, so "
              "defined without the aspect rather than with one of them: %s"
              % ", ".join(sorted(report["breakable_two_ways"])))
    if report["properties_not_read"]:
        print("  item properties this tool has no reading for, so not carried: %s"
              % "; ".join(sorted(report["properties_not_read"])))
        print("      the source writes a property as a number into itempropdef.2da "
              "(a potion's spell is 15, a weapon's damage bonus is 16); the tool reads "
              "the armour bonus and the spells a use casts, and what the rest are worth is "
              "the source's own number with no place in the items subschema yet (#122)")
    print("  things a room offers to look at, their definition carrying words the "
          "room's own text does not say: %d"
          % len(report["definitions_with_a_description"]))
    if report["scenery_a_space_holds"]:
        print("  scenery the author made something of, placed as a thing a space holds, so "
              "a room offers it: %s" % ", ".join(report["scenery_a_space_holds"]))
        print("      the words are the definition's, and a definition describes a kind: "
              "a resref placed more than once would say them everywhere a space held one")
    if report["described_two_ways"]:
        print("  things placed more than once whose placements are described differently, "
              "so defined with no words rather than one of them: %s"
              % ", ".join(sorted(report["described_two_ways"])))
    if report["verbs_from_the_source"]:
        print("  things the original offered a verb on besides looking at them, carried as "
              "the definition's own uses: %d definition(s)" % report["verbs_from_the_source"])
    if report["verbs_from_the_kind"]:
        print("  things this tool gave a verb to because of the kind of thing they are, the "
              "source's own palette naming the kind (VERBS_BY_KIND): %d definition(s)"
              % report["verbs_from_the_kind"])
        print("      a potion is one of them: the source ships it inside something, where a "
              "placement carries no box, and drinking it is its last - the thing goes, and "
              "how much it does is the source's number, which is not carried (#122)")
    if report["words_from_the_table"]:
        print("  uses this tool gave words to, the source's script not being here to say "
              "them: %s" % ", ".join(sorted(report["words_from_the_table"])))
    if report["described_from_the_table"]:
        print("  definitions this tool gave the thing's own words to, so a room offers looking "
              "at them and no verb: %s"
              % ", ".join("%s (a %s left behind)" % (identifier, READ_AS_WORDS.get(identifier))
                          for identifier in sorted(report["described_from_the_table"])))
        print("      those words are the definition's description - its own words, where a "
              "thing says something about itself (ScriptsAndState.md §5) - and the box the "
              "source offered it under says nothing else here (READ_AS_WORDS)")
    for identifier in sorted(report["described_by_the_tool"]):
        print("  a thing the source described with nothing, described by this tool: %s - \"%s\""
              % (identifier, report["described_by_the_tool"][identifier]))
    if report["described_by_the_tool"]:
        print("      the original's items are described by the base game rather than by this "
              "module, in BioWare's own words about its own adventure, and this tool reads "
              "the module and not the installation, so no such line is reachable: these "
              "words are this tool's own, written in the module's voice, and the author's "
              "to rewrite (nwn_item_text.json)")
    if report["item_words_for_no_definition"]:
        print("  words written for a thing this module does not hold, so nothing reads "
              "them: %s" % ", ".join(sorted(report["item_words_for_no_definition"])))
        print("      an entry is keyed by the definition's id, and a definition exists only "
              "where the module places the thing or ships its blueprint")
    if report["item_words_not_written"]:
        print("  things this tool has words for and the source described for itself, so "
              "the source's words stand and these were not written: %s"
              % ", ".join(sorted(report["item_words_not_written"])))
    if report["words_a_thing_speaks"]:
        for said in report["words_a_thing_speaks"]:
            print("  a conversation read as words about the thing that carries it, the "
                  "source's box holding no talk: %s" % said)
        print("      one line with no replies and no script behind it is the author "
              "writing about the thing rather than talking with it, and a thing's own "
              "words are its description - what a room offers a player who looks at it "
              "(SPOKEN_AS_WORDS)")
    if report["spoken_as_words_refused"]:
        print("  conversations this tool was told to read as words about a thing and "
              "found to be a talk instead, so left where they are: %s"
              % "; ".join(report["spoken_as_words_refused"]))
    if report["verbs_two_ways"]:
        print("  things placed more than once whose placements offer different verbs, so "
              "defined with none rather than one of them: %s"
              % ", ".join(sorted(report["verbs_two_ways"])))
    if report["descriptions_without_a_place"]:
        print("  an author's words about a thing with no blueprint and no resref to be "
              "defined by, so nothing reads them: %d"
              % len(report["descriptions_without_a_place"]))
        for said in report["descriptions_without_a_place"]:
            print("      %s" % said)
    print("  the source's own stack size and charges on a placed thing are not carried: the "
          "items subschema's units are undefined (#122); its cost is, for a kind a player "
          "may pick up (economy.cost)")
    if report["blueprints_named_two_ways"]:
        print("  blueprints their placements name two different things, so defined unnamed: "
              "%s" % ", ".join(sorted(report["blueprints_named_two_ways"])))
    if report["placements_without_a_definition"]:
        print("  things whose blueprint the catalogue could not name, so the document "
              "holds a reference and no definition: %d placement(s) of %d blueprint(s) "
              "(%s) - a bug in this run, not a policy"
              % (report["placements_without_a_definition"],
                 len(report["undefined_blueprints"]),
                 ", ".join(sorted(report["undefined_blueprints"]))))
    print("  creature definitions: %d - %d blueprints the module ships and %d stock ones it "
          "defines its own copy of; %d with no name in the source" % (
              report["creature_definitions"], len(report["shipped_creatures"]),
              report["stock_creatures"],
              report["creature_definitions_without_a_name"]))
    if report["creatures_dropped_unplaced"]:
        print("  people the module ships which nothing reaches - no room places them, no "
              "action brings them in - so left out: %s"
              % ", ".join(report["creatures_dropped_unplaced"]))
    if report["creatures_named_from_the_table"]:
        print("  named from this tool's names table, the source having no words for them: %d"
              % len(report["creatures_named_from_the_table"]))
    if report["creature_definitions_still_unnamed"]:
        print("  people with no name to show, so a space they stand in says only that "
              "something is here: %s"
              % ", ".join(report["creature_definitions_still_unnamed"]))
    if report["placements_without_a_creature_definition"]:
        print("  people whose blueprint the catalogue could not name, so the document "
              "holds a reference and no definition: %d occupant(s) of %d blueprint(s) "
              "(%s) - a bug in this run, not a policy"
              % (report["placements_without_a_creature_definition"],
                 len(report["undefined_creatures"]),
                 ", ".join(sorted(report["undefined_creatures"]))))
    for link in report["unresolved_links"]:
        print("  unresolved link: %s" % link)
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
