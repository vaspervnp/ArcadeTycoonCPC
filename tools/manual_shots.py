#!/usr/bin/env python3
"""Screenshots for the manuals (docs/img), in English and in Greek.

    python3 tools/manual_shots.py            (make docs runs it)

Plays a short game in the headless emulator once per language: title page,
starter page, the first shop, a bigger shop with all four rooms, a kantina
and the staff, the decor page, the basement, the shop open, the frappe
running low, a police alert and the month report, and the f1 help page. Then a second game is moved on through the calendar:
1986 and its new games, 2002 and the euro, the ending. The Revive8bit
loading screen is copied from the test run in build/shots/.
"""
import os
import shutil
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import test_headless as th  # noqa: E402
from test_headless import JOY_FIRE, KEY_DOWN, KEY_LEFT, KEY_RIGHT, help_close, help_open, tap  # noqa: E402

IMG = os.path.join(th.ROOT, "docs", "img")


class Game:
    def __init__(self, lang):
        self.lang = lang
        self.sym = th.symbols()
        th.LOOP = self.sym["loop_count"]
        self.c = th.boot(self.sym, choice=None)
        if lang == "gr":
            tap(self.c, "L")
            self.c.run_frames(20)

    def byte(self, name, off=0):
        return self.c.read_ram(self.sym[name] + off, 1)[0]

    def poke(self, name, value, off=0):
        self.c.write_ram(self.sym[name] + off, bytes([value]))

    def snap(self, name):
        self.c.screenshot(os.path.join(IMG, f"{name}_{self.lang}.png"), aspect=True)
        print("  img", f"{name}_{self.lang}.png")

    def until(self, cond, limit=3000, step=10):
        for _ in range(limit // step):
            if cond():
                return True
            self.c.run_frames(step)
        return cond()


def play(lang):
    g = Game(lang)
    c, sym, byte, poke, snap, until = g.c, g.sym, g.byte, g.poke, g.snap, g.until
    snap("title")
    help_open(c, sym)                            # the f1 help page
    snap("help")
    if lang == "en":                             # page 2: the Greek words
        c.key_down(" "); c.run_frames(6); c.key_up(" ")
        until(lambda: byte("help_pg") == 1)
        c.run_frames(40)
        snap("glossary")
    help_close(c, sym)

    c.key_down("1"); c.run_frames(6); c.key_up("1")
    until(lambda: byte("in_starter") == 1)
    c.run_frames(60)
    snap("starters")
    c.key_down(" "); c.run_frames(6); c.key_up(" ")
    until(lambda: byte("in_starter") == 0 and byte("full_hud") == 0 and c.mode == 0)
    th.run_loops(c, 20)
    snap("shop")

    # a bigger shop: money, three more rooms, a fourth cabinet, the kantina
    c.write_ram(sym["money"], (3_000_000).to_bytes(4, "little"))
    for x, y in ((7, 6), (2, 3), (7, 3)):
        poke("cur_x", x); poke("cur_y", y)
        tap(c, "X")
    poke("cur_x", 7); poke("cur_y", 6)
    poke("sel_machine", 3)                       # Galaxias '82
    tap(c, " ")
    poke("cur_x", 2); poke("cur_y", 3)
    poke("sel_machine", th.ITEM_KANTINA)
    tap(c, " ")
    for k in "FBKJ":
        tap(c, k)

    # the basement, with its gambling machines
    poke("cur_x", 4); poke("cur_y", 5)
    tap(c, "U")
    tap(c, "V")
    tap(c, " ")
    tap(c, KEY_RIGHT); tap(c, KEY_RIGHT)
    tap(c, " ")
    poke("sel_machine", th.ITEM_POKER)
    tap(c, KEY_LEFT); tap(c, KEY_LEFT); tap(c, KEY_DOWN); tap(c, KEY_DOWN)
    tap(c, " ")
    tap(c, KEY_RIGHT); tap(c, KEY_RIGHT)
    poke("sel_machine", th.ITEM_BARBOUTI)
    tap(c, " ")
    tap(c, KEY_LEFT)
    th.run_loops(c, 10)
    snap("basement")
    tap(c, "V")

    for k in "EGTC":                             # the staff
        tap(c, k)
    poke("cur_x", 5); poke("cur_y", 4)
    th.run_loops(c, 10)
    snap("shop_big")
    th.menu_open(c, sym)                         # the ENTER menu
    snap("menu")
    th.press(c, th.KEY_ENTER)                    # BUY: the list of what to buy
    c.run_frames(80)
    snap("buy_list")
    th.press(c, th.KEY_ESC)
    c.run_frames(80)
    th.press(c, th.KEY_ESC)
    th.run_loops(c, 10)

    tap(c, "D")                                  # decor: neon and posters
    c.run_frames(10)
    for k in "3434":
        c.key_down(k); c.run_frames(4); c.key_up(k); c.run_frames(10)
    c.run_frames(10)
    snap("decor")
    c.key_down(" "); c.run_frames(4); c.key_up(" ")
    th.run_loops(c, 10)

    tap(c, "S")                                  # open for business
    c.run_frames(900)
    snap("open")
    poke("juice_stock", 0)                       # the frappe running low
    poke("frappe_stock", 4)
    st = th.strings()
    found = until(lambda: byte("msg_id") == st["STR_MSG_LOW_F"], 6000, 1)
    c.run_frames(12)                             # the HUD redraws it (both buffers)
    print("  low-stock warning", "seen" if found else "NOT seen", byte("msg_id"))
    snap("low")
    tap(c, "F")
    poke("heat", 255)                            # the police
    until(lambda: byte("alarm") == 1, 2000, 1)
    c.run_frames(10)
    snap("alert")
    tap(c, "H")
    tap(c, " ")                                  # fast forward to the report
    until(lambda: byte("full_hud") == 1, 6000, 25)
    c.run_frames(20)
    snap("report")


def years(lang):
    """A second game, moved on through the calendar."""
    g = Game(lang)
    c, sym, byte, poke, snap, until = g.c, g.sym, g.byte, g.poke, g.snap, g.until
    th.start_shop(c, sym, "1")
    c.write_ram(sym["money"], (20_000_000).to_bytes(4, "little"))

    def month_through():
        tap(c, "S")
        tap(c, " ")
        until(lambda: c.mode == 1 and byte("full_hud") and byte("phase") == 1, 12500, 25)

    def next_month():
        tap(c, " ")
        until(lambda: byte("full_hud") == 0 and c.mode == 0, 1500)
        th.run_loops(c, 4)

    c.write_ram(sym["year"], (1985).to_bytes(2, "little"))
    poke("month", 11)
    month_through()
    next_month()                                 # January 1986: era 2
    poke("cur_x", 5); poke("cur_y", 7)
    poke("sel_machine", 6)                       # Souvlaki Fighter
    tap(c, " ")
    poke("cur_x", 1); poke("cur_y", 7)
    poke("sel_machine", 31)                      # TAB -> Periptero, with its line
    c.set_joystick_type(1)
    c.joystick(JOY_FIRE); th.run_loops(c, 2); c.joystick(0); th.run_loops(c, 2)
    c.set_joystick_type(0)
    th.run_loops(c, 10)
    snap("catalogue")

    c.write_ram(sym["year"], (2001).to_bytes(2, "little"))
    poke("month", 11)
    month_through()
    next_month()                                 # January 2002: euros
    snap("euro")
    poke("month", 5)
    month_through()
    next_month()                                 # July 2002, the last month
    month_through()
    tap(c, " ")
    until(lambda: c.mode == 1 and byte("full_hud") == 1 and byte("in_title") == 0, 1500)
    c.run_frames(60)
    snap("ending")
    tap(c, " ")
    until(lambda: byte("full_hud") == 0, 1500)
    c.run_frames(30)
    snap("the_end")


def main():
    if not os.path.exists(th.DSK):
        sys.exit("build/ufadiko.dsk missing -- run make first")
    os.makedirs(IMG, exist_ok=True)
    for lang in ("en", "gr"):
        print(lang + ":")
        play(lang)
        years(lang)
    shutil.copy(os.path.join(th.SHOTS, "00a_revive8bit.png"), os.path.join(IMG, "revive8bit.png"))


if __name__ == "__main__":
    main()
