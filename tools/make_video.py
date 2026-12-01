#!/usr/bin/env python3
"""A ten-minute video of the game in English: build/video/ufadiko_en.mp4

    python3 tools/make_video.py            (make video)

Plays a scripted game in the headless emulator, frame by frame at 50 Hz:
every frame goes to ffmpeg, and the sound chip's registers are read once a
frame and synthesised afterwards (the emulator has no audio; see
tools/render_music.py). Captions explain what is going on; where the script
skips ahead in time (and tops up the cash so the tour can show everything),
a caption says so.
"""
import array
import multiprocessing
import os
import subprocess
import sys
import wave

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import render_music as rm  # noqa: E402
import test_headless as th  # noqa: E402
from cpc import (JOY_FIRE, KEY_DOWN, KEY_ENTER, KEY_ESC, KEY_F1, KEY_LEFT,  # noqa: E402
                 KEY_RIGHT, KEY_UP)

ROOT = th.ROOT
OUT = os.path.join(ROOT, "build", "video")
FPS = 50
TARGET = 10 * 60 * FPS                  # ten minutes
W, H = 768, 272                         # the emulator's picture (one row per scanline)
M_HIDE = 26


class Director:
    def __init__(self):
        os.makedirs(OUT, exist_ok=True)
        self.sym = th.symbols()
        th.LOOP = self.sym["loop_count"]
        self.c = th.CPC()
        self.frames = 0
        self.psg = []
        self.subs = []                  # (start, end, text)
        self.raw = os.path.join(OUT, "video_raw.mkv")
        self.ff = subprocess.Popen(
            ["ffmpeg", "-y", "-loglevel", "error", "-f", "rawvideo", "-pix_fmt", "rgb24",
             "-s", f"{W}x{H}", "-r", str(FPS), "-i", "-",
             "-c:v", "libx264", "-preset", "ultrafast", "-qp", "0", self.raw],
            stdin=subprocess.PIPE)

    # ---- time
    def run(self, n=1):
        for _ in range(n):
            self.c.run_frames(1)
            self.ff.stdin.write(self.c.image().tobytes())
            self.psg.append(bytes(self.c.psg_regs()))
            self.frames += 1

    def secs(self, s):
        self.run(int(s * FPS))

    def until(self, cond, limit_s=30, step=1):
        for _ in range(int(limit_s * FPS / step)):
            if cond():
                return True
            self.run(step)
        return cond()

    # ---- state
    def byte(self, name, off=0):
        return self.c.read_ram(self.sym[name] + off, 1)[0]

    def poke(self, name, value, size=1):
        self.c.write_ram(self.sym[name], value.to_bytes(size, "little"))

    def cash(self):
        return int.from_bytes(self.c.read_ram(self.sym["money"], 4), "little")

    # ---- keys
    def key(self, k, hold=4, after=10):
        self.c.key_down(k)
        self.run(hold)
        self.c.key_up(k)
        self.run(after)

    def tab(self, after=14):
        """TAB (the emulator has no TAB key: fire 2 does the same)."""
        self.c.set_joystick_type(1)
        self.c.joystick(JOY_FIRE)
        self.run(4)
        self.c.joystick(0)
        self.run(after)
        self.c.set_joystick_type(0)

    def keys(self, seq, after=10):
        for k in seq:
            self.key(k, after=after)

    def goto(self, x, y, after=6):
        """Walk the cursor there with the arrow keys, so it shows."""
        for _ in range(20):
            cx, cy = self.byte("cur_x"), self.byte("cur_y")
            if (cx, cy) == (x, y):
                return
            k = (KEY_RIGHT if cx < x else KEY_LEFT) if cx != x else (KEY_DOWN if cy < y else KEY_UP)
            self.key(k, after=after)
        self.poke("cur_x", x)
        self.poke("cur_y", y)

    def select(self, item):
        """TAB until that item is the one to buy (its line shows on the HUD)."""
        for _ in range(20):
            if self.byte("sel_machine") == item:
                return
            self.tab()
        self.poke("sel_machine", item)
        self.run(6)

    def buy(self, item, x, y):
        self.goto(x, y)
        self.select(item)
        self.secs(0.8)
        self.key(" ", after=30)

    def caption(self, text, seconds):
        self.subs.append((self.frames, self.frames + int(seconds * FPS), text))

    # ---- pages
    def shop_ready(self):
        return (self.byte("full_hud") == 0 and self.byte("in_title") == 0
                and self.byte("in_help") == 0 and self.byte("in_menu") == 0)

    def open_month(self):
        self.key("S", after=20)
        self.until(lambda: self.byte("phase") == 1, 5)

    def to_report(self, fast=True):
        if fast and not self.byte("fast"):
            self.key(" ", after=4)
        self.until(lambda: self.byte("full_hud") == 1, 120)
        self.secs(0.5)

    def next_month(self):
        self.key(" ", after=10)
        self.until(self.shop_ready, 60)
        self.secs(0.5)

    def finish(self):
        self.ff.stdin.close()
        self.ff.wait()


# ----------------------------------------------------------------- sound ---
def synth_chunk(frames):
    """Like render_music.synth, but raw levels (normalised later) and with the
    phases carried from the chunk before (close enough at a chunk edge)."""
    out = array.array("f")
    phase = [0.0, 0.0, 0.0]
    npos = 0.0
    for r in frames:
        mix = r[7]
        nstep = rm.CLOCK / (16 * max(1, r[6] & 31)) / rm.RATE
        chans = []
        for ch in range(3):
            per = r[2 * ch] | ((r[2 * ch + 1] & 15) << 8)
            step = rm.CLOCK / (16 * max(1, per)) / rm.RATE if per >= 5 else 0.0
            vol = rm.VOL[r[8 + ch] & 15]
            if vol:
                chans.append((ch, step, not (mix >> ch) & 1, not (mix >> (ch + 3)) & 1, vol))
        for _ in range(rm.FRAME):
            n = rm.NOISE[int(npos) & 0x1FFFF]
            npos += nstep
            acc = 0.0
            for ch, step, tone_on, noise_on, vol in chans:
                level = True
                if tone_on and step:
                    phase[ch] = (phase[ch] + step) % 1.0
                    level = phase[ch] < 0.5
                if noise_on:
                    level = level and n
                if level:
                    acc += vol
            out.append(acc)
    return out


def write_audio(psg, path):
    chunks = [psg[i:i + 1500] for i in range(0, len(psg), 1500)]
    with multiprocessing.Pool() as pool:
        parts = pool.map(synth_chunk, chunks)
    total = sum(len(p) for p in parts)
    mean = sum(sum(p) for p in parts) / total
    peak = max(max(abs(v - mean) for v in p) for p in parts) or 1
    scale = 0.85 * 32767 / peak
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(rm.RATE)
        for p in parts:
            w.writeframes(array.array("h", (int((v - mean) * scale) for v in p)).tobytes())


def write_ass(subs, path):
    """The captions, one at a time, centred in the band above the picture."""
    def t(f):
        cs = f * 100 // FPS
        return f"{cs // 360000}:{cs // 6000 % 60:02}:{cs // 100 % 60:02}.{cs % 100:02}"
    subs = sorted(subs)
    with open(path, "w", encoding="utf-8") as f:
        f.write("[Script Info]\nScriptType: v4.00+\nPlayResX: 1536\nPlayResY: 1216\n"
                "WrapStyle: 2\n\n[V4+ Styles]\n"
                "Format: Name, Fontname, Fontsize, PrimaryColour, SecondaryColour, "
                "OutlineColour, BackColour, Bold, Italic, Underline, StrikeOut, ScaleX, "
                "ScaleY, Spacing, Angle, BorderStyle, Outline, Shadow, Alignment, MarginL, "
                "MarginR, MarginV, Encoding\n"
                "Style: Cap,DejaVu Sans,34,&H0000FFFF,&H0000FFFF,&H00000000,&H00000000,"
                "1,0,0,0,100,100,0,0,1,2,0,8,20,20,44,1\n\n[Events]\n"
                "Format: Layer, Start, End, Style, Name, MarginL, MarginR, MarginV, Effect, Text\n")
        for i, (a, b, text) in enumerate(subs):
            if i + 1 < len(subs):
                b = min(b, subs[i + 1][0])     # never two at once
            f.write(f"Dialogue: 0,{t(a)},{t(b)},Cap,,0,0,0,,{text}\n")


# ---------------------------------------------------------------- script ---
def play(d):
    c, sym = d.c, d.sym

    # the CPC, BASIC, RUN"UFADIKO, the Revive8bit screen while it loads
    d.run(150)
    c.insert_disc(th.DSK)
    d.caption("Arcade Tycoon: Ufadiko - Amstrad CPC 6128 - Revive8bit 2026", 6)
    d.secs(1)
    for ch in 'RUN"UFADIKO':
        d.key(ch, hold=3, after=4)
    d.key(KEY_ENTER, hold=3, after=4)
    d.caption("The loading screen stays up while the game loads from the disc", 6)
    d.until(lambda: d.byte("in_title") == 1 and c.pc < 0x8000, 40)

    # the title page and its music; f1: the keys, and the Greek words
    d.caption("Thessaloniki, 1982. The title page and its tune (a hasapiko)", 8)
    d.secs(10)
    d.caption("F1 from any screen: every key on one page", 5)
    d.key(KEY_F1, after=10)
    d.until(lambda: d.byte("in_help") and d.byte("full_hud"), 5)
    d.secs(5)
    d.caption("...and in English, a second page with the Greek words in the game", 7)
    d.key(" ", after=10)
    d.until(lambda: d.byte("help_pg") == 1, 5)
    d.secs(8)
    d.key(" ", after=10)
    d.until(lambda: d.byte("in_help") == 0, 5)
    d.secs(2)

    # a new game: the starter page
    d.caption("1: a new game. Choose three of the four 1982 cabinets", 7)
    d.key("1", after=10)
    d.until(lambda: d.byte("in_starter") == 1, 20)
    d.secs(3)
    d.key("3", after=30)
    d.key("4", after=40)
    d.secs(2)
    d.key(" ", after=10)
    d.until(d.shop_ready, 20)

    # the first shop
    d.caption("750.000 drachmas, minus the cabinets. One small room near Kamara", 6)
    d.secs(4)
    d.caption("Move the cursor; TAB steps through what you can buy, with a one-liner each", 7)
    d.goto(4, 7)
    for _ in range(3):
        d.tab(after=40)
    d.secs(1)
    d.caption("ENTER: a menu of what you can do right now. Arrows, ENTER, ESC", 7)
    d.key(KEY_ENTER, after=10)
    d.until(lambda: d.byte("in_menu") and d.byte("full_hud"), 5)
    d.secs(2)
    d.keys([KEY_DOWN] * 4, after=12)
    d.secs(2)
    d.key(KEY_ESC, after=10)
    d.until(d.shop_ready, 5)
    d.secs(1)

    # January 1982
    d.caption("S opens the shop: one month is thirty days of three seconds", 6)
    d.open_month()
    d.caption("Customers queue at the till, buy tokens (marka) and pick the popular games", 8)
    d.secs(30)
    d.caption("SPACE: fast forward to the end of the month", 4)
    d.to_report()
    d.caption("The month report: takings, rent, electricity (DEI), wages... and the profit", 7)
    d.secs(7)
    d.next_month()

    # February: one more cabinet, another month
    d.caption("February: one more cabinet with the takings", 5)
    d.buy(2, 5, 7)                               # Gaidaros Kong
    d.secs(1)
    d.open_month()
    d.secs(15)
    d.to_report()
    d.secs(4)

    # ---- a few good years on: the shop grows
    d.poke("year", 1983, 2)
    d.poke("month", 8)
    d.poke("money", 4_000_000, 4)
    d.next_month()
    d.caption("Skipping ahead to October 1983 (cash topped up for the tour)", 6)
    d.secs(4)
    d.caption("X knocks down a wall: three more rooms to rent", 6)
    for x, y in ((7, 6), (2, 3), (7, 3)):
        d.goto(x, y, after=4)
        d.key("X", after=30)
    d.secs(1)
    d.caption("A kantina, and stock: F frappe, B bougatsa, K toast, J Amita Motion", 7)
    d.buy(40, 2, 3)
    d.keys(["F", "B", "K", "J"], after=20)
    d.caption("Staff: an electrician, a guard, a lookout, a second cashier", 6)
    d.keys(["E", "G", "T", "C"], after=30)
    d.caption("Kamaki, a pinball from 1982", 4)
    d.buy(30, 7, 6)
    d.secs(1)

    d.caption("D: decor. Neon signs and posters bring people in; fans clear the smoke", 7)
    d.key("D", after=10)
    d.until(lambda: d.byte("full_hud") == 1, 5)
    d.secs(2)
    d.keys(["3", "4", "2", "1"], after=30)
    d.secs(3)
    d.key(" ", after=10)
    d.until(d.shop_ready, 5)
    d.secs(1)

    d.caption("U digs a secret basement. V looks downstairs", 6)
    d.goto(4, 5, after=4)
    d.key("U", after=30)
    d.key("V", after=20)
    d.caption("Gambling only goes in the basement: froutakia and video poker", 6)
    d.buy(41, 4, 5)
    d.buy(41, 6, 5)
    d.buy(42, 4, 7)
    d.secs(1)
    d.key("V", after=20)
    d.secs(1)

    # October 1983, open: kantina, low stock, police
    d.caption("Open again: a busier shop", 4)
    d.open_month()
    d.secs(20)
    d.poke("juice_stock", 0)
    d.poke("frappe_stock", 4)
    st = th.strings()
    d.caption("Running low: the message line says so, with the key to order more", 7)
    d.until(lambda: d.byte("msg_id") == st["STR_MSG_LOW_F"], 40)
    d.secs(4)
    d.key("F", after=40)
    d.secs(6)
    d.caption("The basement brings in money, and heat. Above 80 heat, the police may come", 7)
    d.key("V", after=10)
    d.secs(6)
    d.key("V", after=10)
    d.poke("heat", 255)
    d.until(lambda: d.byte("alarm") == 1, 40)
    d.caption("Police! The border flashes and the siren plays. ENTER: hide is at the top", 6)
    d.secs(1)
    d.key(KEY_ENTER, after=10)
    d.until(lambda: d.byte("in_menu") and d.byte("full_hud"), 5)
    d.secs(1.5)
    d.key(KEY_ENTER, after=10)
    d.until(d.shop_ready, 5)
    d.caption("Hidden in time: no fine, but the basement stays shut this month", 5)
    d.secs(6)
    d.to_report()
    d.secs(5)

    # ---- 1986: the next era from the disc
    d.poke("year", 1985, 2)
    d.poke("month", 11)
    d.next_month()
    d.caption("January 1986: a new era. Its cabinets were just loaded from the disc", 7)
    d.secs(5)
    d.caption("Souvlaki Fighter, a 1986 release, and the Periptero pinball", 6)
    d.buy(6, 4, 7)
    d.buy(32, 8, 7)
    d.caption("Downstairs: the digital barbouti (1985)", 4)
    d.key("V", after=20)
    d.buy(43, 6, 7)
    d.key("V", after=20)
    d.open_month()
    d.caption("Kids, grown-ups and the odd kagouras, who kicks machines when he loses", 8)
    d.secs(30)
    d.poke("heat", 255)
    d.until(lambda: d.byte("alarm") == 1, 40)
    d.caption("Police again. B pays a fakelaki (a bribe in an envelope)", 6)
    d.secs(1.5)
    d.key("B", after=20)
    d.secs(5)
    d.to_report()
    d.secs(5)

    # ---- 1997, Thessaloniki, Cultural Capital
    d.poke("year", 1996, 2)
    d.poke("month", 11)
    d.poke("money", 40_000_000, 4)
    d.next_month()
    d.caption("1997: Thessaloniki is the Cultural Capital of Europe. Tourists!", 7)
    d.secs(4)
    d.caption("Prices are in the drachmas of the day: inflation, 1982-2002", 6)
    d.buy(20, 4, 3)                              # Time Krisi (light gun)
    d.buy(19, 6, 3)                              # Metalliko Saligkari
    d.buy(16, 6, 7)                              # Dafni USA (sit-down)
    d.key(".", after=10)
    d.key(".", after=10)
    d.key(".", after=10)
    d.open_month()
    d.secs(30)
    d.to_report()
    d.secs(5)

    # ---- 2002: the euro, the law, the end
    d.poke("year", 2001, 2)
    d.poke("month", 11)
    d.next_month()
    d.caption("January 2002: the euro. 1 euro = 340,75 drachmas", 6)
    d.secs(6)
    d.open_month()
    d.secs(10)
    d.to_report()
    d.secs(3)
    d.poke("month", 5)
    d.next_month()
    d.caption("July 2002: Law 3037/2002 bans electronic games. The last month", 7)
    d.secs(6)
    d.open_month()
    d.secs(8)
    d.to_report()
    d.secs(5)
    d.key(" ", after=10)
    d.secs(1)
    d.caption("The end of an era: twenty years summed up, and what the papers call you", 8)
    d.secs(12)
    d.key(" ", after=10)
    d.until(lambda: d.byte("full_hud") == 0, 30)
    d.caption("Arcade Tycoon: Ufadiko - Revive8bit 2026 - Vasper", 12)
    left = TARGET - d.frames
    d.run(max(left, 15 * FPS))


def main():
    if not os.path.exists(th.DSK):
        sys.exit("build/ufadiko.dsk missing -- run make first")
    d = Director()
    play(d)
    d.finish()
    print(f"  {d.frames} frames ({d.frames / FPS / 60:.1f} min)")
    wav = os.path.join(OUT, "audio.wav")
    ass = os.path.join(OUT, "captions.ass")
    write_audio(d.psg, wav)
    write_ass(d.subs, ass)
    mux(d.raw, wav, ass)


def mux(raw, wav, ass):
    out = os.path.join(OUT, "ufadiko_en.mp4")
    # the picture 2x (square pixels: 768x544 -> 1536x1088) under a black band
    # for the captions, 1536x1216 in all
    subprocess.run(
        ["ffmpeg", "-y", "-loglevel", "error", "-i", raw, "-i", wav,
         "-vf", f"scale=1536:1088:flags=neighbor,pad=1536:1216:0:128:black,ass={ass}",
         "-c:v", "libx264", "-preset", "medium", "-crf", "18", "-pix_fmt", "yuv420p",
         "-c:a", "aac", "-b:a", "128k", "-shortest", "-movflags", "+faststart", out],
        check=True)
    print(f"  {os.path.relpath(out, ROOT)} ({os.path.getsize(out) // (1 << 20)} MB)")


if __name__ == "__main__":
    if sys.argv[1:] == ["--mux"]:                # captions / sound again, no replay
        mux(os.path.join(OUT, "video_raw.mkv"), os.path.join(OUT, "audio.wav"),
            os.path.join(OUT, "captions.ass"))
    else:
        main()
