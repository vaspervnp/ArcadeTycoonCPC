#!/usr/bin/env python3
"""Boot build/ufadiko.dsk in CPCEC on every CRTC type and check the screens.

    python3 tools/cpcectest.py [crtc types, default 0 1 2 3 4]      (make cpcec)

CPCEC (~/tools/cpcec, locally patched for headless frame shots, driven by
tools/cpcecshot.sh) emulates the CRTC types, the gate array and the floppy
controller far more closely than the headless test emulator. For each type:

  * the Revive8bit screen is up while the game loads (frame 300);
  * the title page comes up with its picture (frame 1500);
  * 1 is pressed: ERA82.BIN streams in through AMSDOS, SPACE takes the
    starter page's three cabinets, and the shop appears with the HUD
    (frame 2300);
  * the shop frame is pixel-identical to the one on CRTC type 0, so the
    Mode 0 / Mode 1 split lands on the same line on every CRTC.

Shots go to build/cpcec/.
"""
import os
import subprocess
import sys

from PIL import Image, ImageChops

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "build", "cpcec")
DSK = os.path.join(ROOT, "build", "ufadiko.dsk")
KEY_1 = 8 * 8 + 0                       # matrix line 8, bit 0
KEY_SPACE = 5 * 8 + 7                   # matrix line 5, bit 7
FRAMES = (300, 1500, 2300)
PRESS = f"{KEY_1}:1520-1526,{KEY_SPACE}:1800-1806"   # New game, then the starter page

YELLOW = (255, 255, 0)                  # HUD pen 1
MAGENTA = (180, 0, 180)                 # carpet (CPCEC: half intensity = 180)
BLUE = (0, 0, 180)
failures = []


def check(cond, what):
    print(("  ok   " if cond else "  FAIL ") + what)
    if not cond:
        failures.append(what)


def colours(im, box):
    return {c for _, c in im.crop(box).getcolors(1 << 16)}


def shots(crtc):
    prefix = os.path.join(OUT, f"g{crtc}_")
    for f in FRAMES:
        p = f"{prefix}{f:05d}.bmp"
        if os.path.exists(p):
            os.remove(p)
    env = dict(os.environ, CPCEC_KEYS=PRESS)
    subprocess.run([os.path.join(ROOT, "tools", "cpcecshot.sh"), DSK, prefix,
                    ",".join(map(str, FRAMES)), str(crtc)], env=env, check=False)
    return [Image.open(f"{prefix}{f:05d}.bmp").convert("RGB")
            if os.path.exists(f"{prefix}{f:05d}.bmp") else None for f in FRAMES]


def main():
    types = [int(a) for a in sys.argv[1:]] or [0, 1, 2, 3, 4]
    os.makedirs(OUT, exist_ok=True)
    ref = None
    for g in types:
        print(f"CRTC type {g}:")
        splash, title, shop = shots(g)
        if not all((splash, title, shop)):
            check(False, "CPCEC wrote all the shots")
            continue
        w, h = shop.size
        check(len(colours(splash, (0, 0, w, h))) > 8, "Revive8bit screen while loading")
        check(len(colours(title, (0, 0, w, h * 6 // 10))) > 8 and
              YELLOW in colours(title, (0, h * 7 // 10, w, h)), "title picture and menu")
        top, hud = colours(shop, (0, 0, w, h * 6 // 10)), colours(shop, (0, h * 7 // 10, w, h))
        check(MAGENTA in top and BLUE in top, "shop floor above (Mode 0)")
        check(YELLOW in hud and MAGENTA not in hud, "HUD text below (Mode 1)")
        if ref is None:
            ref = shop
        else:
            check(ImageChops.difference(ref, shop).getbbox() is None,
                  f"shop frame identical to CRTC type {types[0]}")
    print("FAILED: " + ", ".join(failures) if failures else "all CPCEC checks passed")
    sys.exit(1 if failures else 0)


if __name__ == "__main__":
    main()
