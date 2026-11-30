#!/usr/bin/env python3
"""The BASIC loader: REVIVE8BIT's screen while the game loads, then the game.

    python3 tools/make_loader.py      -> build/ufadiko.bas (AMSDOS ASCII)

`RUN"UFADIKO` puts assets/revive8b.scr up at &C000 in Mode 0, loads the
game's files into their banks underneath it, holds the picture for ten
seconds (or until SPACE) and calls the engine - the same front door as the
other Revive8bit CPC games.

It is generated rather than typed because the palette is the artist's:
assets/revive8b.txt gives the sixteen firmware inks, one per pen, and a
re-exported picture with a new note re-writes the loader.

Load order matters:
  * MEMORY &3FFF first, before there is a variable to lose, so the files
    loaded at &4000 land above BASIC's stack;
  * the picture first, so it is on screen while everything else loads;
  * the hold is counted after the loads: TIME stands still while the disc
    is read (interrupts off), and it counts 1/300 s, so ten seconds is 3000.
"""
import os
import re

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ART = os.path.join(ROOT, "assets")
BUILD = os.path.join(ROOT, "build")

SPLASH = "revive8b"             # REVIVE8B.SCR on the disc: 16K screen dump
SCREEN_BYTES = 16384
HOLD_SECONDS = 10
TICKS_PER_SECOND = 300
KEY_SPACE = 47


def inks():
    """Firmware ink per pen, from the artist's palette note."""
    rows = {}
    for line in open(os.path.join(ART, SPLASH + ".txt")):
        m = re.match(r"\s*(\d+)\s+(\d+)\s+&([0-9A-Fa-f]{2})\s", line)
        if m:
            pen, firmware, hw = int(m[1]), int(m[2]), int(m[3], 16)
            assert 0 <= firmware <= 26 and 0x40 <= hw <= 0x5F, (pen, firmware, hw)
            rows[pen] = firmware
    assert sorted(rows) == list(range(16)), sorted(rows)
    return [rows[p] for p in range(16)]


def main():
    n = os.path.getsize(os.path.join(ART, SPLASH + ".scr"))
    if n != SCREEN_BYTES:
        raise SystemExit(f"{SPLASH}.scr is {n} bytes, a whole screen is {SCREEN_BYTES}")
    ink = inks()
    lines = [
        "10 MODE 0:BORDER 0:MEMORY &3FFF",
        "20 " + ":".join(f"INK {p},{ink[p]}" for p in range(0, 8)),
        "30 " + ":".join(f"INK {p},{ink[p]}" for p in range(8, 16)),
        f'40 LOAD"{SPLASH.upper()}.SCR",&C000',
        # sprites -> bank &C4, text -> &C7 (above the firmware copy), title
        # picture -> &C6 (the background bank, free until the shop is drawn)
        '50 OUT &7F00,&C4:LOAD"GFX1.BIN",&4000:OUT &7F00,&C7:LOAD"TEXT.BIN",&5C00',
        '60 OUT &7F00,&C6:LOAD"SPLASH.BIN",&4000:OUT &7F00,&C0',
        '70 LOAD"ENGINE.BIN",&4000',
        f"80 t=TIME+{HOLD_SECONDS * TICKS_PER_SECOND}",
        f"90 WHILE TIME<t AND INKEY({KEY_SPACE})=-1:WEND",
        "100 CALL &4000",
    ]
    os.makedirs(BUILD, exist_ok=True)
    path = os.path.join(BUILD, "ufadiko.bas")
    with open(path, "wb") as f:
        f.write(("\r\n".join(lines) + "\r\n").encode("ascii") + b"\x1a")
    print(f"loader: {len(lines)} lines, {SPLASH.upper()}.SCR held {HOLD_SECONDS}s or until SPACE")


if __name__ == "__main__":
    main()
