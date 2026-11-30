#!/usr/bin/env python3
"""Boot build/ufadiko.dsk in the headless CPC 6128 emulator and take screenshots.

Uses the floooh/chips based emulator wrapper at $CPCEMU (default ~/cpcemu).

    python3 tools/test_headless.py            # boot + scripted play, PNGs in build/shots/
    python3 tools/test_headless.py --split    # report where the Mode 0/1 split lands

Exit status is non-zero if a check fails.
"""
import argparse
import os
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.environ.get("CPCEMU", os.path.expanduser("~/cpcemu")))
from cpc import CPC, KEY_RIGHT, KEY_DOWN, KEY_UP, KEY_LEFT, KEY_DELETE  # noqa: E402

DSK = os.path.join(ROOT, "build", "ufadiko.dsk")
SHOTS = os.path.join(ROOT, "build", "shots")
SYM = os.path.join(ROOT, "build", "rasmoutput.sym")

failures = []


def check(cond, what):
    print(("  ok   " if cond else "  FAIL ") + what)
    if not cond:
        failures.append(what)


def symbols():
    """rasm symbol file: 'label #addr ...' per line."""
    out = {}
    if os.path.exists(SYM):
        for line in open(SYM, errors="replace"):
            parts = line.split()
            if len(parts) >= 2 and parts[1].startswith("#"):
                try:
                    out[parts[0].lower()] = int(parts[1][1:], 16)
                except ValueError:
                    pass
    return out


def boot():
    c = CPC()
    c.run_frames(150)
    c.insert_disc(DSK)
    c.type_text('RUN"UFADIKO\n')
    for _ in range(40):           # loader: ~2 files from disc
        c.run_frames(25)
        if c.mode == 0 and c.pc < 0x4000:
            break
    c.run_frames(50)
    return c


def shot(c, name):
    os.makedirs(SHOTS, exist_ok=True)
    path = os.path.join(SHOTS, name + ".png")
    c.screenshot(path, aspect=True)
    print("  shot", os.path.relpath(path, ROOT))
    return path


LOOP = None  # address of loop_count, set in main()


def run_loops(c, n, limit=100):
    """Run until the game's main loop has gone round n more times."""
    if LOOP is None:
        c.run_frames(6 * n)
        return 0
    start, frames = c.read_ram(LOOP, 1)[0], 0
    while (c.read_ram(LOOP, 1)[0] - start) & 0xFF < n and frames < limit:
        c.run_frames(1)
        frames += 1
    return frames


def tap(c, key):
    """Press a key for two main-loop iterations, then release for two."""
    c.key_down(key)
    run_loops(c, 2)
    c.key_up(key)
    run_loops(c, 2)


def check_split(c):
    """Paint test lines around the split into both buffers and look at them.

    Line 159 gets Mode 0 pen 1 (playfield blue) and line 161 Mode 1 pen 1 (HUD
    yellow). If the mode/ink switch landed inside either line, part of that
    line would show the other colour.
    """
    play = c.palette()[0x44 & 0x1F]   # hardware colour of ink &44 (blue)
    hud = c.palette()[0x4A & 0x1F]    # ink &4A (bright yellow)
    saved = {}
    for base in (0x8000, 0xC000):
        for line, val in ((159, 0xC0), (161, 0xF0)):
            off = base + (line & 7) * 0x800 + (line >> 3) * 80
            saved[off] = c.read_ram(off, 80)
            c.write_ram(off, bytes([val]) * 80)
    c.run_frames(2)
    img = c.image()
    px = img.load()
    w, h = img.size
    border = px[2, 2]
    top = next(y for y in range(h) if any(px[x, y] != border for x in range(0, w, 4)))
    xs = [x for x in range(w) if px[x, top + 100] != border]
    x0, x1 = xs[0], xs[-1]

    def colours(y):
        return {px[x, y] for x in range(x0, x1 + 1)}

    print(f"  playfield starts at framebuffer row {top}, x {x0}-{x1}")
    check(colours(top + 159) == {play}, f"line 159 is all Mode 0 pen 1 ({colours(top + 159)})")
    check(colours(top + 161) == {hud}, f"line 161 is all Mode 1 pen 1 ({colours(top + 161)})")
    for off, data in saved.items():
        c.write_ram(off, data)


def month_test(c, sym, cash):
    """Milestone 3: open the shop, let a month run, read the report."""
    def u32(name):
        return int.from_bytes(c.read_ram(sym[name], 4), "little")

    def byte(name):
        return c.read_ram(sym[name], 1)[0]

    cust = sym["cust_tab"]

    def active():
        return sum(1 for i in range(8) if c.read_ram(cust + i * 18, 1)[0])

    # Uzay Marauders (cell 4,5) is one play from breaking down
    cond = sym["cond_map"]
    c.write_ram(cond + 54, bytes([1]))

    print("open the shop (S):")
    before = cash()
    tap(c, "S")
    check(byte("phase") == 1, "phase = open")
    most, frames, seen_play = 0, 0, False
    for _ in range(40):                  # ~16 s of shop life at normal speed
        c.run_frames(20)
        frames += 20
        most = max(most, active())
        states = {c.read_ram(cust + i * 18, 1)[0] for i in range(8)}
        seen_play |= 6 in states
        if most >= 3 and seen_play:
            break
    shot(c, "04_open")
    n = active()
    f = run_loops(c, 25, limit=400)
    check(f <= 100, f"open shop with {n} customers draws at {50 * 25 / max(f, 1):.0f} fps "
          f"(25 loops in {f} frames)")
    check(most >= 2, f"customers come in (up to {most} at once)")
    check(seen_play, "somebody reaches a machine and plays")
    check(u32("m_visitors") > 0, f"visitors counted ({u32('m_visitors')})")
    check(cash() > before, f"token sales raise the cash ({before} -> {cash()})")

    print("fast forward to the end of the month:")
    tap(c, " ")
    check(byte("fast") == 1, "fast forward on")
    for _ in range(400):
        c.run_frames(25)
        frames += 25
        if c.mode == 1 and byte("phase") == 1 and byte("full_hud"):
            break
    check(byte("full_hud") == 1, f"month report page shown (after ~{frames} frames)")
    takings = u32("m_takings")
    bills = u32("m_bills")
    check(takings > 0, f"takings {takings}")
    check(bills == 30000 + 25000 + 3000 * 2, f"bills = rent + wages + DEI for 2 machines ({bills})")
    check(byte("m_broken") == 1, "the worn-out Uzay Marauders broke down")
    c.run_frames(10)
    shot(c, "05_report_gr")
    tap(c, "L")
    c.run_frames(10)
    shot(c, "06_report_en")

    print("next month:")
    tap(c, " ")
    c.run_frames(30)
    check(byte("phase") == 0, "back to the prep phase")
    check(byte("month") == 1, "it is February")
    check(byte("full_hud") == 0, "split screen restored")
    check(u32("m_visitors") == 0, "monthly counters cleared")
    shot(c, "07_february")

    print("repair the broken machine (R on it):")
    for _ in range(2):
        tap(c, KEY_LEFT)
    for _ in range(2):
        tap(c, KEY_DOWN)
    before = cash()
    tap(c, "R")
    check(before - cash() == 90000, f"full repair costs 90.000 ({before - cash()})")
    check(c.read_ram(cond + 54, 1)[0] == 100, "condition back to 100")
    tap(c, "R")
    check(c.read_ram(cond + 54, 1)[0] == 100 and before - cash() == 90000,
          "repairing a working machine costs nothing")

    print("token price:")
    tap(c, ".")
    tap(c, ".")
    check(byte("token_price") == 30, f"two presses of . -> 30 ({byte('token_price')})")
    for _ in range(6):
        tap(c, ",")
    check(byte("token_price") == 10, f"floor at 10 ({byte('token_price')})")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--split", action="store_true")
    args = ap.parse_args()

    if not os.path.exists(DSK):
        sys.exit("build/ufadiko.dsk missing -- run make first")
    sym = symbols()
    global LOOP
    LOOP = sym.get("loop_count")
    print("boot:")
    c = boot()
    check(c.pc < 0x4000, f"engine running from low RAM (PC=#{c.pc:04X})")
    shot(c, "01_boot")
    check_split(c)
    if args.split:
        sys.exit(1 if failures else 0)
    frames = run_loops(c, 50)
    check(frames <= 55, f"idle main loop keeps 50 fps ({frames} frames for 50 loops)")

    money = sym.get("money")
    def cash():
        return int.from_bytes(c.read_ram(money, 4), "little") if money else None
    start = cash()
    check(start == 750000, f"starting cash 750000 (got {start})")

    print("place Uzay Marauders at the start cell:")
    tap(c, " ")
    after = cash()
    check(after == 750000 - 180000, f"cash after buying = 570000 (got {after})")

    print("move right twice, pick machine 2 (Puck-Makis), place:")
    tap(c, KEY_RIGHT); tap(c, KEY_RIGHT)
    tap(c, "2"); tap(c, " ")
    check(cash() == 570000 - 220000, f"cash = 350000 (got {cash()})")

    print("move up, 3 = Gaidaros Kong, place; then try the counter (blocked):")
    tap(c, KEY_UP); tap(c, KEY_UP); tap(c, "3"); tap(c, " ")
    check(cash() == 350000 - 200000, f"cash = 150000 (got {cash()})")
    for _ in range(4):
        tap(c, KEY_LEFT)
    for _ in range(4):
        tap(c, KEY_DOWN)
    before = cash()
    tap(c, " ")
    check(cash() == before, "placing on a walkway/counter cell is refused")
    shot(c, "02_placed_en")

    print("sell the Gaidaros Kong (half price back):")
    for _ in range(4):
        tap(c, KEY_UP)
    for _ in range(4):
        tap(c, KEY_RIGHT)
    tap(c, KEY_DELETE)
    check(cash() == 150000 + 100000, f"cash after selling = 250000 (got {cash()})")

    print("switch to Greek:")
    tap(c, "L")
    lang = sym.get("language")
    check(lang is None or c.read_ram(lang, 1)[0] == 1, "language = Greek")
    c.run_frames(10)
    shot(c, "03_greek")

    month_test(c, sym, cash)

    print("FAILED: " + ", ".join(failures) if failures else "all checks passed")
    sys.exit(1 if failures else 0)


if __name__ == "__main__":
    main()
