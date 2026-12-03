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
from cpc import (CPC, KEY_RIGHT, KEY_DOWN, KEY_UP, KEY_LEFT, KEY_DELETE, KEY_F1,  # noqa: E402
                 KEY_ENTER, KEY_ESC, JOY_FIRE, _lib)
M_BUY, M_PRICE_UP, M_OPEN, M_HIDE, M_BRIBE = 1, 5, 7, 26, 27   # menu.asm label rows

T_STAIRS_DOWN = 13
OBJ_GUARD, OBJ_LOOKOUT = 0x83, 0x84
ITEM_KANTINA, ITEM_FROUTAKI, ITEM_POKER, ITEM_BARBOUTI = 40, 41, 42, 43
PIN_PERIPTERO = 32
UZAY_CELL, PUCK_CELL, GAIDAROS_CELL = 53, 55, 73   # the starter page's places in room 1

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


def boot(sym=None, choice="1", dsk=DSK):
    """Boot the disc, wait for the title page, pick New game (1) / Load (2),
    and wait until the shop is on screen."""
    sym = sym or symbols()
    c = CPC()
    c.run_frames(150)
    c.insert_disc(dsk)
    c.type_text('RUN"UFADIKO\n')
    title, loops = sym["in_title"], sym["loop_count"]
    for _ in range(80):                 # loader: 5 files from disc
        c.run_frames(25)
        if c.pc < 0x8000 and c.read_ram(title, 1)[0] == 1:
            break
    c.run_frames(25)
    if choice is None:
        return c
    start_shop(c, sym, choice)
    return c


def start_shop(c, sym, choice):
    """On the title page: press 1 / 2 and wait for the shop's main loop.
    New game passes the starter page with its default choice (Uzay
    Marauders, Puck-Makis, Gaidaros Kong)."""
    loops = sym["loop_count"]
    before = c.read_ram(loops, 1)[0]
    c.key_down(choice)
    c.run_frames(6)
    c.key_up(choice)
    if choice == "1":
        for _ in range(150):            # ERA82.BIN from disc, then the page
            c.run_frames(10)
            if c.read_ram(sym["in_starter"], 1)[0]:
                break
        c.run_frames(10)
        c.key_down(" ")
        c.run_frames(6)
        c.key_up(" ")
    for _ in range(150):                # era pack(s) from disc, then the shop
        c.run_frames(10)
        if (c.read_ram(loops, 1)[0] != before and c.read_ram(sym["full_hud"], 1)[0] == 0
                and c.mode == 0):
            break
    c.run_frames(50)


def bank(c, n, size=16384):
    """Contents of 16K RAM bank n (4-7 = the extra 64K)."""
    p = _lib.cpcemu_ram_ptr(c._h, n)
    return bytes(p[0:size])


def songs():
    """SONG_* ids from build/music.asm."""
    out = {}
    for line in open(os.path.join(ROOT, "build", "music.asm")):
        if line.startswith("SONG_"):
            name, _, value = line.split()
            out[name] = int(value)
    return out


def strings():
    """STR_* ids from build/strings_equ.asm."""
    out = {}
    for line in open(os.path.join(ROOT, "build", "strings_equ.asm")):
        parts = line.split()
        if len(parts) == 3 and parts[1].lower() == "equ":
            out[parts[0]] = int(parts[2].replace("#", "0x"), 0)
    return out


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


def press(c, key, after=12):
    """Press and release a key by frames (for pages outside the main loop)."""
    c.key_down(key)
    c.run_frames(6)
    c.key_up(key)
    c.run_frames(after)


def help_open(c, sym):
    """f1, then wait until the help page is on screen."""
    press(c, KEY_F1)
    for _ in range(50):
        if c.read_ram(sym["in_help"], 1)[0] and c.read_ram(sym["full_hud"], 1)[0]:
            break
        c.run_frames(2)
    c.run_frames(4)


def help_close(c, sym, key=KEY_F1):
    """f1 (or SPACE) on the help page, then wait until it has gone."""
    press(c, key)
    for _ in range(100):
        if not c.read_ram(sym["in_help"], 1)[0]:
            break
        c.run_frames(2)
    c.run_frames(40)


def menu_open(c, sym):
    """RETURN, then wait until the menu is on screen -> its label rows."""
    press(c, KEY_ENTER)
    for _ in range(100):
        if c.read_ram(sym["in_menu"], 1)[0] and c.read_ram(sym["full_hud"], 1)[0]:
            break
        c.run_frames(2)
    c.run_frames(30)
    n = c.read_ram(sym["menu_n"], 1)[0]
    return list(c.read_ram(sym["menu_list"], n))


def menu_pick(c, sym, row):
    """Down to the entry with label row `row`, RETURN; wait until it is gone."""
    entries = list(c.read_ram(sym["menu_list"], c.read_ram(sym["menu_n"], 1)[0]))
    for _ in range(entries.index(row)):
        press(c, KEY_DOWN, 4)
    press(c, KEY_ENTER)
    for _ in range(100):
        if not c.read_ram(sym["in_menu"], 1)[0]:
            break
        c.run_frames(2)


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
    c.write_ram(cond + UZAY_CELL, bytes([1]))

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
    st = strings()
    msgs = set()
    for _ in range(2000):
        c.run_frames(5)
        frames += 5
        msgs.add(byte("msg_id"))
        if c.mode == 1 and byte("phase") == 1 and byte("full_hud"):
            break
    check(st["STR_MSG_NOSNACK"] in msgs, "no kantina yet: hungry ones are told to buy one")
    check(not msgs & {st["STR_MSG_HUNGRY"], st["STR_MSG_THIRSTY"]},
          "and never 'NO FOOD LEFT' without a kantina")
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
    c.write_ram(sym["cur_x"], bytes([UZAY_CELL % 10]))
    c.write_ram(sym["cur_y"], bytes([UZAY_CELL // 10]))
    before = cash()
    tap(c, "R")
    check(before - cash() == 90000, f"full repair costs 90.000 ({before - cash()})")
    check(c.read_ram(cond + UZAY_CELL, 1)[0] == 100, "condition back to 100")
    tap(c, "R")
    check(c.read_ram(cond + UZAY_CELL, 1)[0] == 100 and before - cash() == 90000,
          "repairing a working machine costs nothing")

    print("token price:")
    tap(c, ".")
    tap(c, ".")
    check(byte("token_price") == 30, f"two presses of . -> 30 ({byte('token_price')})")
    for _ in range(6):
        tap(c, ",")
    check(byte("token_price") == 10, f"floor at 10 ({byte('token_price')})")


def basement_test(c, sym, cash):
    """Milestone 4: basement, froutakia, kantina, staff, police."""
    def u32(name):
        return int.from_bytes(c.read_ram(sym[name], 4), "little")

    def byte(name, off=0):
        return c.read_ram(sym[name] + off, 1)[0]

    def poke(name, value, off=0):
        c.write_ram(sym[name] + off, bytes([value]))

    def run_until(cond, frames, step=10):
        n = 0
        while n < frames and not cond():
            c.run_frames(step)
            n += step
        return n

    c.write_ram(sym["money"], (2_000_000).to_bytes(4, "little"))
    tap(c, "."); tap(c, ".")                     # tokens back to 20

    print("knock down the walls (X): rooms 2, 3 and 4:")
    def x_at(x, y):
        poke("cur_x", x); poke("cur_y", y)
        tap(c, "X")
    x_at(7, 3)
    check(byte("rooms_open") == 1, "room 4 first: refused (not next to an open room)")
    before = cash()
    x_at(7, 6); x_at(2, 3); x_at(7, 3)
    check(byte("rooms_open") == 15, f"all four rooms open ({byte('rooms_open'):#x})")
    check(before - cash() == 3 * 300000, f"300.000 a wall in 1982 ({before - cash()})")
    check(byte("room_map", 33) in (0, 1) and byte("room_map", 77) in (0, 1),
          "their floor is laid")
    c.run_frames(10)
    shot(c, "25_rooms_open")
    poke("cur_x", 4); poke("cur_y", 5)

    print("dig the basement (U):")
    before = cash()
    tap(c, "U")
    check(byte("basement") == 1, "basement dug")
    check(before - cash() == 350000, f"digging costs 350.000 ({before - cash()})")
    check(byte("room_map", 28) == T_STAIRS_DOWN, "stairs down in the back right corner")

    print("downstairs (V): two froutakia and a video poker:")
    tap(c, "V")
    check(byte("view") == 1, "looking at the basement")
    check(byte("sel_machine") == ITEM_FROUTAKI, "item switched to froutaki")
    tap(c, " ")                                  # froutaki at (4,15)
    tap(c, KEY_RIGHT); tap(c, KEY_RIGHT)
    tap(c, " ")                                  # froutaki at (6,15)
    poke("sel_machine", ITEM_POKER)              # video poker (TAB cycles to it)
    tap(c, KEY_LEFT); tap(c, KEY_LEFT); tap(c, KEY_DOWN); tap(c, KEY_DOWN)
    tap(c, " ")                                  # video poker at (4,17)
    tap(c, KEY_RIGHT); tap(c, KEY_RIGHT)
    poke("sel_machine", ITEM_BARBOUTI)           # and a digital barbouti
    before = cash()
    tap(c, " ")                                  # at (6,17)
    check(byte("obj_map", 176) == ITEM_BARBOUTI + 1 and before - cash() == 180000,
          f"digital barbouti placed for 180.000 ({before - cash()})")
    tap(c, KEY_LEFT); tap(c, KEY_LEFT)
    check(byte("obj_map", 154) == ITEM_FROUTAKI + 1 and byte("obj_map", 156) == ITEM_FROUTAKI + 1,
          "froutakia placed")
    check(byte("obj_map", 174) == ITEM_POKER + 1, "video poker placed")
    shot(c, "08_basement")

    print("upstairs: a kantina, stock, staff:")
    tap(c, "V")
    check(byte("view") == 0 and byte("sel_machine") == 0, "back upstairs, arcade items")
    tap(c, KEY_LEFT); tap(c, KEY_LEFT)            # cursor (4,7) -> (2,3)
    for _ in range(4):
        tap(c, KEY_UP)
    poke("sel_machine", ITEM_KANTINA)            # kantina
    tap(c, " ")
    check(byte("obj_map", 32) == ITEM_KANTINA + 1, f"kantina placed at (2,3) ({byte('obj_map', 32)})")
    before = cash()
    tap(c, "F"); tap(c, "B")
    check(byte("frappe_stock") == 10 and byte("bougatsa_stock") == 10, "10 frappes, 10 bougatses")
    check(before - cash() == 5000 + 7500, f"stock cost 12.500 ({before - cash()})")
    before = cash()
    tap(c, "K"); tap(c, "J")
    check(byte("toast_stock") == 10 and byte("juice_stock") == 10, "10 toasts, 10 Amita Motion")
    check(before - cash() == 10000 + 3750, f"their cost 13.750 ({before - cash()})")
    tap(c, "E"); tap(c, "G"); tap(c, "T"); tap(c, "C")
    check(byte("cashier2") == 1 and byte("obj_map", 62) == 0x81, "a second cashier behind the counter")
    check(byte("elec_hired") and byte("guard_hired") and byte("lookout_hired"), "staff hired")
    check(byte("obj_map", 27) == OBJ_GUARD and byte("obj_map", 95) == OBJ_LOOKOUT,
          "guard at the stairs, lookout at the door")
    shot(c, "09_ground_staff")

    print("decor (D): an exhaust fan:")
    tap(c, "D")
    c.run_frames(10)
    check(byte("full_hud") == 1, "the decor page")
    before = cash()
    c.key_down("2"); c.run_frames(4); c.key_up("2"); c.run_frames(10)
    check(byte("decor_fans") == 1 and before - cash() == 80000,
          f"a fan for 80.000 ({before - cash()})")
    shot(c, "26_decor")
    c.key_down(" "); c.run_frames(4); c.key_up(" "); c.run_frames(10)
    run_loops(c, 4)
    check(byte("full_hud") == 0, "SPACE: back to the shop")

    print("open: electrician, kantina, froutakia:")
    poke("cond_map", 10, PUCK_CELL)              # Puck-Makis badly worn
    tap(c, "S")
    check(byte("phase") == 1, "open")
    run_until(lambda: byte("cond_map", PUCK_CELL) == 100, 3000)
    check(byte("cond_map", PUCK_CELL) == 100, "the electrician serviced the Puck-Makis")
    check(u32("m_repairs") >= 5000, f"parts booked ({u32('m_repairs')})")
    run_until(lambda: u32("m_kantina") > 0 and u32("m_gambling") > 0, 4000)
    check(u32("m_kantina") > 0, f"kantina sales ({u32('m_kantina')})")
    check(u32("m_gambling") > 0, f"froutaki takings ({u32('m_gambling')})")
    tap(c, "V")
    c.run_frames(20)
    shot(c, "10_basement_open")
    tap(c, "V")

    print("the kantina running low, while open:")
    st = strings()
    poke("juice_stock", 0)
    poke("frappe_stock", 4)
    run_until(lambda: byte("msg_id") == st["STR_MSG_LOW_F"], 3000, 2)
    check(byte("msg_id") == st["STR_MSG_LOW_F"] and byte("low_flags") == 1,
          "three frappes left: FRAPPE RUNNING LOW! F: ORDER MORE")
    poke("frappe_stock", 1)
    run_until(lambda: byte("msg_id") == st["STR_MSG_OUT_F"], 3000, 2)
    check(byte("msg_id") == st["STR_MSG_OUT_F"], "the last one: NO FRAPPE LEFT! F: ORDER MORE")
    supplies = u32("m_supplies")
    tap(c, "F")
    check(byte("frappe_stock") >= 9 and u32("m_supplies") - supplies == 5000,
          f"F orders ten more while open ({byte('frappe_stock')}, {u32('m_supplies') - supplies})")

    print("police: hide the machines (H):")
    poke("heat", 255)
    run_until(lambda: byte("alarm") == 1, 2000)
    check(byte("alarm") == 1, "raid alert")
    for _ in range(150):                 # an effect (a coin, a bleep) has
        c.run_frames(1)                  # channel C first: the siren between
        r = c.psg_regs()
        if r[4] in (150, 200) and byte("sfx_len") == 0:
            break
    check(r[4] in (150, 200) and r[5] == 0 and r[10] == 11 and not r[7] & 4,
          f"police siren on channel C (period {r[4]}, volume {r[10]})")
    c.run_frames(8)
    shot(c, "11_alert")
    entries = menu_open(c, sym)
    check(entries[:2] == [M_HIDE, M_BRIBE], f"police: the menu starts with hide and fakelaki ({entries[:3]})")
    menu_pick(c, sym, M_HIDE)
    run_loops(c, 4)
    check(byte("alarm") == 0 and byte("bsmt_closed") == 1 and byte("heat") == 0,
          "hidden: no alarm, basement shut, heat gone")
    fines = u32("m_fines")
    check(fines == 0, "hiding costs nothing")

    print("finish the month:")
    poke("frappe_stock", 2)                      # still low at the end of it
    poke("low_flags", 1)
    tap(c, " ")
    run_until(lambda: byte("full_hud") == 1, 4000, 25)
    check(byte("full_hud") == 1, "report shown")
    check(u32("m_wages") == 25000 + 20000 + 30000 + 28000 + 15000, f"wages for 5 ({u32('m_wages')})")
    check(u32("m_rent") == 70000, f"rent with basement and three more rooms 70.000 ({u32('m_rent')})")
    shot(c, "12_report_m4")
    tap(c, " ")
    c.run_frames(30)
    check(byte("msg_id") in (st["STR_MSG_LOW_F"], st["STR_MSG_OUT_F"]),
          "the next prep reminds you to order frappe")

    print("next month: a fakelaki (B), then a raid that gets through:")
    c.write_ram(sym["money"], (2_000_000).to_bytes(4, "little"))
    tap(c, "S")
    c.run_frames(300)
    poke("heat", 255)
    run_until(lambda: byte("alarm") == 1, 3000)
    check(byte("alarm") == 1, "raid alert again")
    before = cash()
    tap(c, "B")
    check(byte("alarm") == 0, "the sergeant takes the envelope")
    check(u32("m_fines") == 100000, f"fakelaki 100.000 ({u32('m_fines')})")
    poke("heat", 255)
    run_until(lambda: byte("alarm") == 1, 3000)
    check(byte("alarm") == 1, "and again")
    run_until(lambda: byte("alarm") == 0, 400, 5)
    c.run_frames(5)                              # raid_hit clears the alarm first
    check(u32("m_fines") == 350000, f"raided: fine 250.000 on top ({u32('m_fines')})")
    check(byte("obj_map", 154) == 0 and byte("obj_map", 156) == 0 and byte("obj_map", 174) == 0,
          "gambling machines confiscated")
    check(byte("closing") == 1, "shop shut for the month")
    run_until(lambda: byte("full_hud") == 1, 3000, 25)
    check(byte("full_hud") == 1, "report after the raid")
    shot(c, "13_report_raid")


def era_test(c, sym, cash):
    """Milestone 5: a new era streamed from the disc, inflation, second-hand
    prices, then save (W) and load the game on a freshly booted machine."""
    st = strings()

    def u16(name):
        return int.from_bytes(c.read_ram(sym[name], 2), "little")

    def byte(name, off=0):
        return c.read_ram(sym[name] + off, 1)[0]

    def poke(name, value, size=1):
        c.write_ram(sym[name], value.to_bytes(size, "little"))

    def wait_shop(c, frames=3000):
        n = 0
        while n < frames:
            c.run_frames(10)
            n += 10
            if c.read_ram(sym["full_hud"], 1)[0] == 0 and c.mode == 0:
                break
        run_loops(c, 4)
        return n

    print("December 1985 -> January 1986: the next era from the disc:")
    poke("year", 1985, 2)
    poke("month", 11)
    tap(c, " ")
    wait_shop(c)
    check(byte("month") == 0 and u16("year") == 1986, f"January 1986 ({byte('month')}/{u16('year')})")
    check(byte("now_m") == 48, f"48 months since 1982 ({byte('now_m')})")
    check(byte("infl") == 21, f"price index 21 ({byte('infl')})")
    check(byte("eras_loaded") & 3 == 3, f"ERA86 pack streamed in ({byte('eras_loaded'):#x})")
    era86 = open(os.path.join(ROOT, "build", "era86.bin"), "rb").read()
    games = bank(c, 5)
    check(games[3072:3072 + len(era86)] == era86, "ERA86 cabinets in bank &C5 slot 1")
    check(games[:3072] == open(os.path.join(ROOT, "build", "era82.bin"), "rb").read(),
          "ERA82 cabinets still in slot 0")
    check(byte("news") == st["STR_ERA1"], "era news on the HUD")
    check(byte("full_hud") == 0 and byte("in_title") == 0, "shop back on screen")
    shot(c, "14_1986")

    print("the catalogue in January 1986 (fire 2 = TAB):")
    poke("sel_machine", 0)
    seen = []
    c.set_joystick_type(1)
    for _ in range(14):
        c.joystick(JOY_FIRE)
        run_loops(c, 2)
        c.joystick(0)
        run_loops(c, 2)
        seen.append(byte("sel_machine"))
    c.set_joystick_type(0)
    want = {0, 1, 2, 3, 4, 5, 6, 30, 31, 32, ITEM_KANTINA}
    check(set(seen) == want, f"TAB steps through what is out for the ground floor ({sorted(set(seen))})")

    print("second-hand prices (4+ years old) and the new releases:")
    c.write_ram(sym["money"], (2_000_000).to_bytes(4, "little"))
    check(byte("view") == 0, "ground floor in view")
    poke("cur_x", 4); poke("cur_y", 7)            # an empty cell
    poke("sel_machine", 0)                        # Uzay Marauders (1982)
    before = cash()
    tap(c, " ")
    check(before - cash() == 90000, f"a 1982 cabinet costs half in 1986 ({before - cash()})")
    tap(c, KEY_RIGHT); tap(c, KEY_RIGHT)
    poke("sel_machine", 6)                        # Souvlaki Man (1986)
    before = cash()
    tap(c, " ")
    check(before - cash() == 480000, f"a 1986 release at full price ({before - cash()})")
    tap(c, KEY_RIGHT); tap(c, KEY_RIGHT)
    poke("sel_machine", PIN_PERIPTERO)             # a pinball from 1985
    before = cash()
    tap(c, " ")
    check(before - cash() == 260000 and byte("obj_map", 78) == PIN_PERIPTERO + 1,
          f"the Periptero pinball installed at full price ({before - cash()})")
    c.run_frames(10)
    shot(c, "15_new_cabinet")

    print("save the game (W):")
    saved = {n: c.read_ram(sym[n], 4) for n in ("money", "year")}
    saved_obj = c.read_ram(sym["obj_map"], 200)
    saved_month = byte("month")
    tap(c, "W")
    wait_shop(c)
    check(byte("msg_id") == st["STR_MSG_SAVED"], f"saved message ({byte('msg_id')})")
    image = c.disc_image()
    check(b"UFADIKO SAV" in image, "UFADIKO.SAV in the disc directory")
    path = os.path.join(ROOT, "build", "saved.dsk")
    open(path, "wb").write(image)

    print("a fresh machine: Load (2):")
    d = boot(sym, choice="2", dsk=path)
    for n, v in saved.items():
        check(d.read_ram(sym[n], 4) == v, f"{n} restored")
    check(d.read_ram(sym["month"], 1)[0] == saved_month, "month restored")
    check(d.read_ram(sym["obj_map"], 200) == saved_obj, "the machines are where they were")
    check(d.read_ram(sym["eras_loaded"], 1)[0] & 3 == 3, "both era packs loaded for 1986")
    check(d.read_ram(sym["msg_id"], 1)[0] == st["STR_MSG_LOADED"], "loaded message")
    check(d.mode == 0, "shop on screen after loading")
    shot(d, "16_loaded")


def sound_test(c, sym):
    """Milestone 6: the shop radio, M, and an effect on top of the music."""
    song = songs()

    def byte(name):
        return c.read_ram(sym[name], 1)[0]

    print("sound:")
    check(byte("music_on") == 1 and byte("music_song") == song["SONG_SHOP"],
          "the shop radio plays after New game")
    seen = set()
    for _ in range(50):
        c.run_frames(1)
        r = c.psg_regs()
        seen.add((r[0], r[2], r[8], r[9]))
    check(len(seen) > 10, f"the PSG registers move with the tune ({len(seen)} states in 1 s)")
    tap(c, "M")
    check(byte("radio_off") == 1 and byte("music_on") == 0, "M switches the radio off")
    c.run_frames(5)
    r = c.psg_regs()
    check(r[8] == 0 and r[9] == 0, "and the chip goes quiet")
    tap(c, "M")
    check(byte("radio_off") == 0 and byte("music_on") == 1, "M switches it back on")
    return song


def ending_test(sym):
    """Milestone 6: the euro in 2002, Law 3037/2002 and the ending, on a fresh
    machine: one cabinet, then the calendar is moved on."""
    st, song = strings(), songs()
    c = boot(sym)

    def byte(name):
        return c.read_ram(sym[name], 1)[0]

    def month_through():
        tap(c, "S")
        tap(c, " ")
        for _ in range(500):
            c.run_frames(25)
            if c.mode == 1 and byte("full_hud") and byte("phase") == 1:
                return True
        return False

    def next_month():
        tap(c, " ")
        for _ in range(150):
            c.run_frames(10)
            if byte("full_hud") == 0 and c.mode == 0:
                break
        run_loops(c, 4)

    print("December 2001 -> January 2002: the euro:")
    tap(c, " ")                                   # a cabinet
    c.write_ram(sym["money"], (10_000_000).to_bytes(4, "little"))
    c.write_ram(sym["year"], (2001).to_bytes(2, "little"))
    c.write_ram(sym["month"], bytes([11]))
    check(month_through(), "December report")
    next_month()
    check(byte("euro") == 1, "money in euros from January 2002")
    check(byte("news") == st["STR_EV_EURO"], "the euro news on the HUD")
    shot(c, "17_euro")

    print("June -> July 2002: the last month, then the law:")
    c.write_ram(sym["month"], bytes([5]))
    check(month_through(), "June report")
    next_month()
    check(byte("news") == st["STR_EV_LASTMONTH"], "July 2002: the last month")
    check(month_through(), "July report")
    tap(c, " ")
    c.run_frames(30)
    check(byte("music_song") == song["SONG_ENDING"], "the ending tune")
    check(st["STR_RANK0"] <= byte("end_rank") <= st["STR_RANK4"], "a title from the papers")
    check(c.mode == 1 and byte("full_hud") == 1, "the summing-up page")
    shot(c, "19_ending")
    tap(c, " ")
    for _ in range(80):                          # SPLASH.BIN from the disc again
        c.run_frames(10)
        if byte("full_hud") == 0:
            break
    c.run_frames(20)
    check(byte("full_hud") == 0, "the skyline: THE END (split screen again)")
    shot(c, "20_the_end")
    tap(c, " ")
    c.run_frames(50)
    check(byte("in_title") == 1 and byte("music_song") == song["SONG_TITLE"],
          "SPACE: back to the title page")

    print("pinballs fade at half the speed (item_pop_now, run from the title page):")
    out = 0x3E80
    code = bytes([0xF3, 0x31, 0x00, 0x3F,                                       # di / ld sp,#3F00
                  0x3E, 78, 0x32, sym["now_m"] & 255, sym["now_m"] >> 8,       # ld a,78 / ld (now_m),a
                  0x3E, 30, 0xCD, sym["item_pop_now"] & 255, sym["item_pop_now"] >> 8,
                  0x32, out & 255, out >> 8,                                    # Kamaki (1982 pinball)
                  0x3E, 0, 0xCD, sym["item_pop_now"] & 255, sym["item_pop_now"] >> 8,
                  0x32, (out + 1) & 255, (out + 1) >> 8,                        # Uzay Marauders (1982)
                  0x18, 0xFE])                                                  # jr $
    c.run_code(0x3E00, code, frames=2)
    pin, game = c.read_ram(out, 2)
    check(pin == 5 and game == 2,
          f"six years on: the 1982 pinball at 5 of 7, the 1982 video game at 2 of 6 ({pin}, {game})")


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
    c = boot(sym, choice=None)
    check(c.read_ram(sym["in_title"], 1)[0] == 1, "title page shown")
    check(c.read_ram(sym["music_on"], 1)[0] == 1, "title music playing")
    shot(c, "00_title")
    print("f1 on the title page:")
    help_open(c, sym)
    check(c.read_ram(sym["in_help"], 1)[0] == 1 and c.read_ram(sym["full_hud"], 1)[0] == 1,
          "the help page")
    shot(c, "00c_help")
    press(c, " ")                                # SPACE: page 2, the Greek words
    for _ in range(50):
        if c.read_ram(sym["help_pg"], 1)[0] == 1:
            break
        c.run_frames(2)
    c.run_frames(40)
    check(c.read_ram(sym["in_help"], 1)[0] == 1 and c.read_ram(sym["help_pg"], 1)[0] == 1,
          "SPACE: page 2, the Greek words (English only)")
    shot(c, "00d_glossary")
    help_close(c, sym, " ")
    check(c.read_ram(sym["in_help"], 1)[0] == 0 and c.read_ram(sym["in_title"], 1)[0] == 1,
          "SPACE again: back to the title page")
    c.key_down("2"); c.run_frames(6); c.key_up("2")       # Load, but no save yet
    for _ in range(100):
        c.run_frames(10)
        if c.read_ram(sym["in_title"], 1)[0] == 1 and c.read_ram(sym["full_hud"], 1)[0] == 0:
            break
    c.run_frames(20)
    check(c.read_ram(sym["in_title"], 1)[0] == 1
          and c.read_ram(sym["title_msg"], 1)[0] == strings()["STR_T_NOSAVE"],
          "Load on a disc with no save: back to the title, saying so")
    shot(c, "00b_nosave")
    start_shop(c, sym, "1")
    check(c.read_ram(sym["eras_loaded"], 1)[0] & 1, "era pack ERA82 streamed from the disc")
    sound_test(c, sym)
    check(c.mode == 0, "shop on screen after New game")
    shot(c, "01_boot")
    check_split(c)
    if args.split:
        sys.exit(1 if failures else 0)
    # best of three windows: every HELP_TICKS loops the help line turns a
    # page and that one HUD redraw costs a few frames
    frames = min(run_loops(c, 50) for _ in range(3))
    check(frames <= 55, f"idle main loop keeps 50 fps ({frames} frames for 50 loops)")

    money = sym.get("money")
    def cash():
        return int.from_bytes(c.read_ram(money, 4), "little") if money else None
    obj = sym["obj_map"]
    print("the starter page: three of the four 1982 cabinets:")
    check(c.read_ram(obj + UZAY_CELL, 1)[0] == 1 and c.read_ram(obj + PUCK_CELL, 1)[0] == 2
          and c.read_ram(obj + GAIDAROS_CELL, 1)[0] == 3 and c.read_ram(obj + 75, 1)[0] == 0,
          "Uzay Marauders, Puck-Makis and Gaidaros Kong installed")
    check(cash() == 750000 - 180000 - 220000 - 200000,
          f"paid from the 750.000: 150.000 left (got {cash()})")

    print("a cabinet on the counter (blocked):")
    for _ in range(2):
        tap(c, KEY_LEFT)
    for _ in range(2):
        tap(c, KEY_DOWN)
    before = cash()
    tap(c, " ")
    check(cash() == before, "placing on a walkway/counter cell is refused")
    shot(c, "02_placed_en")

    print("sell the Gaidaros Kong (half price back):")
    tap(c, KEY_RIGHT)                             # (2,7) -> (3,7)
    tap(c, KEY_DELETE)
    check(cash() == 150000 + 100000, f"cash after selling = 250000 (got {cash()})")

    print("switch to Greek:")
    tap(c, "L")
    lang = sym.get("language")
    check(lang is None or c.read_ram(lang, 1)[0] == 1, "language = Greek")
    c.run_frames(10)
    shot(c, "03_greek")

    print("f1 in the shop:")
    before = cash()
    help_open(c, sym)
    check(c.read_ram(sym["in_help"], 1)[0] == 1, "the help page, in Greek")
    shot(c, "03b_help_gr")
    help_close(c, sym, " ")
    run_loops(c, 6)
    check(c.read_ram(sym["in_help"], 1)[0] == 0 and c.read_ram(sym["full_hud"], 1)[0] == 0
          and c.read_ram(sym["phase"], 1)[0] == 0, "SPACE: back to the shop")
    check(cash() == before, "and that SPACE bought nothing")

    print("RETURN: the menu of what can be done now:")
    entries = menu_open(c, sym)
    check(c.read_ram(sym["in_menu"], 1)[0] == 1 and entries[0] == M_BUY and M_OPEN in entries
          and M_HIDE not in entries, f"the prep menu ({len(entries)} entries)")
    shot(c, "03c_menu_gr")
    press(c, KEY_ESC)
    run_loops(c, 6)
    check(c.read_ram(sym["in_menu"], 1)[0] == 0 and c.read_ram(sym["full_hud"], 1)[0] == 0
          and cash() == before, "ESC: back to the shop, nothing done")
    price = c.read_ram(sym["token_price"], 1)[0]
    menu_open(c, sym)
    menu_pick(c, sym, M_PRICE_UP)
    run_loops(c, 6)
    check(c.read_ram(sym["token_price"], 1)[0] == price + 5,
          f"choosing 'token price up' does what . does ({price} -> {c.read_ram(sym['token_price'], 1)[0]})")
    tap(c, ",")

    print("the menu: BUY lists what can be bought, and buys the one chosen:")
    def menu_wait(cond):
        for _ in range(100):
            if cond():
                break
            c.run_frames(2)
        c.run_frames(30)
    byte = lambda n: c.read_ram(sym[n], 1)[0]
    before = cash()
    menu_open(c, sym)                             # BUY is the first entry
    press(c, KEY_ENTER)
    menu_wait(lambda: byte("menu_kind") == 1)
    items = list(c.read_ram(sym["menu_list"], byte("menu_n")))
    check(byte("in_menu") == 1 and items == [0, 1, 2, 3, 40],
          f"January 1982, ground floor: the four games and the kantina ({items})")
    check(items[byte("menu_sel")] == byte("sel_machine"), "it starts on the item selected now")
    shot(c, "03d_buy_list_gr")
    press(c, KEY_ESC)
    menu_wait(lambda: byte("menu_kind") == 0)
    check(byte("in_menu") == 1 and byte("menu_sel") == 0, "ESC: back to the first list, on BUY")
    press(c, KEY_ENTER)
    menu_wait(lambda: byte("menu_kind") == 1)
    for _ in range(items.index(3) - byte("menu_sel")):
        press(c, KEY_DOWN, 4)
    press(c, KEY_ENTER)
    menu_wait(lambda: byte("in_menu") == 0)
    run_loops(c, 6)
    check(byte("sel_machine") == 3 and c.read_ram(obj + 73, 1)[0] == 4
          and cash() == before - 160000,
          f"Galaxias '82 chosen and placed at the cursor ({before} -> {cash()})")
    tap(c, KEY_DELETE)                            # (as it was: no third machine)
    c.write_ram(money, before.to_bytes(4, "little"))
    run_loops(c, 6)

    month_test(c, sym, cash)
    basement_test(c, sym, cash)
    era_test(c, sym, cash)
    ending_test(sym)

    print("FAILED: " + ", ".join(failures) if failures else "all checks passed")
    sys.exit(1 if failures else 0)


if __name__ == "__main__":
    main()
