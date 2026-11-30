#!/usr/bin/env python3
"""Compose the game's tunes and write them in Arkos Tracker's AKG format.

    python3 tools/music.py            -> build/music.asm, build/music_cfg.asm

The game plays its music with the Arkos Tracker AKG player (src/playerakg.asm,
unmodified). This script writes the song data that player reads, so the tunes
can live in the repository as readable text. A song exported from Arkos Tracker
3 ("AKG, source") can replace build/music.asm as long as it keeps the same
subsong order, and its player configuration replaces build/music_cfg.asm.

AKG in brief (what this writer produces; see the player's track reader):
  header   "AT30", arpeggio table, pitch table, instrument table, effect table,
           then one word per subsong
  subsong  replay rate, digichannel, PSG count, loop index, end index, speed,
           base note; then the linker
  linker   per position: 3 track addresses + a linker block (height,
           3 transpositions, speed track, event track); 0 + loop address
  track    one cell per line: b0-5 = note (0-59, from the base note) or
           60 no note / 61 wait n / 62 short wait / 63 escaped note;
           b7 = new instrument (index follows); b6 = effects (not used here)
  instrument  speed (ticks per cell), cells: soft (tone) / no soft no hard
           (noise or silence) with volume, optional noise and arpeggio; 6 ends.

Notation used below (one token per note, durations in tracker lines):
  "d5:4"   D in octave 5 for 4 lines (octave 4 starts at middle C)
  "f#4" "eb4"  sharps and flats; ":n" defaults to the track's last length
  "@lead"  switch instrument for the following notes
  "r:2"    note off for 2 lines
  "-:2"    let the last note ring for 2 more lines
"""
import os
import re

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "build")

# ---- instruments ------------------------------------------------------------
# Each cell: ("tone", volume, arpeggio, noise) or ("noise", volume, noise) or
# ("off",).  Instrument = (speed, [cells]).
def tone(v, arp=0, noise=0):
    return ("tone", v, arp, noise)


def noise(v, n):
    return ("noise", v, n)


def decay(vols, arp=0):
    return [tone(v, arp) for v in vols]


INSTRUMENTS = {
    "empty": (0, [("off",)]),
    # plucked lead: quick attack, long fall
    "lead": (1, decay([12, 15, 14, 13, 12, 12, 11, 11, 10, 10, 10, 9, 9, 9, 8, 8, 8,
                       7, 7, 7, 6, 6, 6, 5, 5, 5, 4, 4, 3, 3, 2, 2, 1])),
    # bouzouki-ish: octave sparkle on the attack, fast tremolo-like fall
    "bouzouki": (1, [tone(14, 12), tone(15), tone(13, 12), tone(13), tone(12), tone(11, 12),
                     tone(11), tone(10), tone(10), tone(9, 12), tone(9), tone(8), tone(8),
                     tone(7, 12), tone(7), tone(6), tone(6), tone(5), tone(5), tone(4),
                     tone(4), tone(3), tone(2), tone(1)]),
    "bass": (1, decay([15, 14, 13, 12, 11, 11, 10, 10, 9, 9, 8, 8, 7, 6, 5, 4, 3, 2, 1])),
    "stab": (1, [tone(11, 12), tone(10), tone(8), tone(6), tone(4), tone(2)]),
    # 80s synth lead: octave arpeggio shimmer, then a held tone
    "synth": (1, [tone(14, 12), tone(14), tone(13, 12), tone(13), tone(12, 12), tone(12),
                  tone(12, 12), tone(11), tone(11), tone(11), tone(10), tone(10), tone(10),
                  tone(10), tone(9), tone(9), tone(9), tone(9), tone(8), tone(8), tone(8),
                  tone(7), tone(7), tone(6), tone(5), tone(4), tone(3), tone(2), tone(1)]),
    "kick": (1, [tone(15, 0, 0), tone(14, -5), tone(13, -10), tone(11, -15), tone(9, -19),
                 tone(6, -22), tone(3, -24)]),
    "snare": (1, [tone(14, 7, 6), noise(13, 6), noise(11, 7), noise(9, 8), noise(7, 9),
                  noise(5, 10), noise(3, 11), noise(1, 12)]),
    "hat": (1, [noise(9, 1), noise(6, 1), noise(3, 1)]),
}
INST_ORDER = ["empty", "lead", "bouzouki", "bass", "stab", "synth", "kick", "snare", "hat"]

# ---- the tunes --------------------------------------------------------------
# Title: "Kamara" - a hasapiko in D hijaz (D Eb F# G A Bb C), 2 bars per pattern
T_MEL = [
    "@bouzouki d5:4 eb5:2 f#5:2 g5:4 f#5:2 eb5:2   d5:6 c5:2 bb4:4 a4:4",
    "a4:2 bb4 c5 d5 eb5:4 d5:2 c5:2                bb4:2 a4 g4 f#4 g4:4 a4:4",
    "d5:4 f#5:2 a5:2 g5:4 f#5:2 eb5:2              f#5:2 g5 f#5 eb5 d5:4 c5:4",
    "bb4:2 c5 d5 eb5 c5 bb4 a4:4                   bb4:2 a4 g4 f#4 d4:8",
]
def oompah(root, fifth):
    return f"{root}:4 {fifth}:4 {root}:4 {fifth}:4"

T_BASS = [
    "@bass " + oompah("d3", "a2") + " " + oompah("g2", "d3"),
    "@bass " + oompah("c3", "g2") + " " + oompah("g2", "d3"),
    "@bass " + oompah("d3", "a2") + " " + oompah("d3", "a2"),
    "@bass " + oompah("c3", "g2") + " " + oompah("d3", "a2"),
]
def stabs(n1, n2):
    return f"-:2 @stab {n1}:4 {n1}:4 {n1}:4 {n1}:2 -:2 {n2}:4 {n2}:4 {n2}:4 {n2}:2"

T_STAB = [stabs("f#4", "bb3"), stabs("eb4", "bb3"), stabs("f#4", "f#4"), stabs("eb4", "f#4")]

# Shop radio: "Ufadiko 1984" - synth pop in A minor, Am F C G
R_MEL = [
    "@synth e5:2 e5 c5 e5:4 d5:2 c5 b4    a4:4 c5 f5 e5:2 d5",
    "e5:2 g5 e5 c5 d5:4 e5:2 g5           d5:6 b4:2 g4:4 b4:4",
    "a5:2 g5 e5 g5 a5:4 c6:2 b5           a5:4 g5:2 f5 e5:4 c5:4",
    "g5:2 e5 c5 e5 g5:4 c6:4              b5:2 a5 g5 d5 b4:8",
]
def octaves(n, lo, hi):
    return " ".join(f"{lo}:2 {hi}:2" for _ in range(n))

R_BASS_BARS = {"Am": ("a2", "a3"), "F": ("f2", "f3"), "C": ("c3", "c4"), "G": ("g2", "g3")}
def rbass(c1, c2):
    a, b = R_BASS_BARS[c1], R_BASS_BARS[c2]
    return "@bass " + octaves(4, *a) + " " + octaves(4, *b)

R_BASS = [rbass("Am", "F"), rbass("C", "G"), rbass("Am", "F"), rbass("C", "G")]
DRUM_BAR = "@kick c4:2 @hat c4:2 @snare c4:2 @hat c4:2 @kick c4:2 @kick c4:2 @snare c4:2 @hat c4:2"
R_DRUMS = [DRUM_BAR + " " + DRUM_BAR] * 4

# Ending: the title theme, slowed down, bouzouki over a held bass
E_MEL = [m.replace("@bouzouki", "@lead") for m in T_MEL]
E_BASS = [
    "@bass d3:8 a2:8 g2:8 d3:8", "@bass c3:8 g2:8 g2:8 d3:8",
    "@bass d3:8 a2:8 d3:8 a2:8", "@bass c3:8 g2:8 d3:16",
]
SILENT = "-:32"

SONGS = [
    # name, speed (ticks per line), [(melody, bass, third)] per position, loop position
    ("TITLE", 5, list(zip(T_MEL, T_BASS, T_STAB)), 0),
    ("SHOP", 6, list(zip(R_MEL, R_BASS, R_DRUMS)), 0),
    ("ENDING", 9, list(zip(E_MEL, E_BASS, [SILENT] * 4)), 0),
]
HEIGHT = 32

NOTE_NAMES = {"c": 0, "d": 2, "e": 4, "f": 5, "g": 7, "a": 9, "b": 11}


def note_index(tok):
    """'f#4' -> 0-based AKG note (C-0 = 0, middle C = c4 = 48)."""
    m = re.fullmatch(r"([a-g])(#|b)?(\d)", tok)
    if not m:
        raise ValueError(f"bad note {tok!r}")
    n = NOTE_NAMES[m.group(1)] + {"#": 1, "b": -1, None: 0}[m.group(2)]
    return n + 12 * int(m.group(3))


def parse(text, inst=None):
    """-> list of events (kind, note, inst, lines), and the last instrument."""
    events, length = [], 1
    for tok in text.split():
        if tok.startswith("@"):
            inst = tok[1:]
            continue
        name, _, ln = tok.partition(":")
        if ln:
            length = int(ln)
        if name == "-":
            events.append(("hold", None, None, length))
        elif name == "r":
            events.append(("off", None, None, length))
        else:
            events.append(("note", note_index(name), inst, length))
    return events, inst


def encode_track(events, base):
    """Track cells for one channel of one position."""
    out, cur_inst, total = [], None, 0

    def wait(lines):            # covers `lines` more lines (>= 1)
        if lines == 1:
            out.append(60)
        elif 2 <= lines <= 5:
            out.append(62 | ((lines - 2) << 6))
        else:
            out.extend([61, lines - 1])

    for kind, note, inst, lines in events:
        total += lines
        if kind == "hold":
            wait(lines)
            continue
        if kind == "off":
            note, inst = base, "empty"
        idx = INST_ORDER.index(inst)
        new = idx != cur_inst
        cur_inst = idx
        rel = note - base
        flag = 0x80 if new else 0
        if 0 <= rel < 60:
            out.append(rel | flag)
        else:
            out.extend([63 | flag, note])
        if new:
            out.append(idx)
        if lines > 1:
            wait(lines - 1)
    if total != HEIGHT:
        raise ValueError(f"track is {total} lines, not {HEIGHT}: {events}")
    return out


def encode_instrument(speed, cells):
    out = [speed]
    for c in cells:
        if c[0] == "off":
            out.append(0)                               # no soft no hard, volume 0
        elif c[0] == "noise":
            _, v, n = c
            out.extend([0x80 | (v << 3), n])            # no soft no hard + noise
        else:
            _, v, arp, nz = c
            if arp == 0 and nz == 0:
                out.append(0x81 | (v << 3))             # soft only, simple
            else:
                out.append(0x01 | (v << 3))             # soft only, more follows
                out.append((0x40 if arp else 0) | nz)
                if arp:
                    out.append(arp & 0xFF)
    out.append(6)                                       # end: silence
    return out


def db(values):
    return "\n".join("        db " + ",".join(str(v) for v in values[i:i + 16])
                     for i in range(0, len(values), 16))


def main():
    os.makedirs(OUT, exist_ok=True)
    lines = ["; generated by tools/music.py -- do not edit",
             "; AKG song data for the Arkos Tracker AKG player",
             "music_data:",
             '        db "AT30"',
             "        dw 0, 0, mus_instruments, 0",
             "        dw " + ", ".join(f"mus_sub_{s[0].lower()}" for s in SONGS),
             "mus_instruments:",
             "        dw " + ", ".join(f"mus_inst_{n}" for n in INST_ORDER)]
    used = {"noise": False, "arp": False, "softnoise": False}
    for name in INST_ORDER:
        speed, cells = INSTRUMENTS[name]
        for c in cells:
            if c[0] == "noise":
                used["noise"] = True
            if c[0] == "tone" and c[2]:
                used["arp"] = True
            if c[0] == "tone" and c[3]:
                used["softnoise"] = True
        lines += [f"mus_inst_{name}:", db(encode_instrument(speed, cells))]

    track_ids = {}
    tracks = []
    for sname, speed, positions, loop in SONGS:
        notes = [note_index(t.partition(":")[0]) for pos in positions for ch in pos
                 for t in ch.split() if t[0] in "abcdefg"]
        base = max(0, min(notes) - 2)
        sub = sname.lower()
        lines += [f"mus_sub_{sub}:",
                  f"        db 2, 0, 1, {loop}, {len(positions) - 1}, {speed}, {base}"]
        chan_inst = [None, None, None]
        for i, pos in enumerate(positions):
            if i == loop:
                lines.append(f"mus_{sub}_loop:")
            names = []
            for c, ch in enumerate(pos):
                events, chan_inst[c] = parse(ch, chan_inst[c])
                cells = tuple(encode_track(events, base))
                key = (cells,)
                if key not in track_ids:
                    track_ids[key] = f"mus_trk{len(track_ids)}"
                    tracks.append((track_ids[key], cells))
                names.append(track_ids[key])
            lines.append(f"        dw {', '.join(names)}, mus_block")
        lines.append(f"        dw 0, mus_{sub}_loop")
    lines += ["mus_block:",
              f"        db {HEIGHT}, 0, 0, 0",
              "        dw mus_special, mus_special",
              "mus_special:",
              "        db 255"]
    for name, cells in tracks:
        lines += [f"{name}:", db(list(cells))]
    lines.append("music_end:")
    for i, s in enumerate(SONGS):
        lines.append(f"SONG_{s[0]} equ {i}")
    open(os.path.join(OUT, "music.asm"), "w").write("\n".join(lines) + "\n")

    cfg = ["; generated by tools/music.py: player features the songs use",
           "PLY_CFG_ConfigurationIsPresent = 1",
           "PLY_CFG_NoSoftNoHard = 1",
           "PLY_CFG_SoftOnly = 1"]
    if used["noise"]:
        cfg.append("PLY_CFG_NoSoftNoHard_Noise = 1")
    if used["softnoise"]:
        cfg.append("PLY_CFG_SoftOnly_Noise = 1")
    if used["arp"]:
        cfg.append("PLY_CFG_SoftOnly_SoftwareArpeggio = 1")
    open(os.path.join(OUT, "music_cfg.asm"), "w").write("\n".join(cfg) + "\n")
    size = sum(len(c) for _, c in tracks)
    print(f"music: {len(SONGS)} songs, {len(tracks)} tracks ({size} bytes of cells)")


if __name__ == "__main__":
    main()
