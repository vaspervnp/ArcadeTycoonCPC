#!/usr/bin/env python3
"""Convert the Aseprite exports + text into CPC-ready data.

Inputs (made by tools/make_sprites.lua through Aseprite):
    assets/tiles.png      16x16 opaque Mode 0 tiles, one row
    assets/items.png      16x32 masked: kantina, froutaki, video poker
    assets/games.png      16x32 masked: the 30 game cabinets (era packs)
    assets/cursor.png     16x16 masked sprites
    assets/people.png     8x16 masked sprites
    assets/sign.png       8x8 masked 'out of order' sign
    tools/font_data.py    5x7 font
    src/strings.txt       English / Greek text

Outputs (build/):
    tiles.bin        tile pixels, 128 bytes per tile (16 rows x 8 bytes)
    gfx1.bin         sprite bank, loaded into extra RAM bank &C4 at &4000
    era82.bin ..     era packs: 6 game cabinets each, streamed into bank &C5
    gfx_equ.asm      offsets of every sprite inside gfx1.bin (+ &4000)
    font.bin         8 bytes per glyph, 1 bpp, codes 32..FONT_LAST
    strings_equ.asm  STR_* equates
    text.bin         string table + text, loaded into bank &C7 at TEXT_BASE
    palette_equ.asm  hardware ink codes for the 16 Mode 0 pens

All PNGs are indexed: palette index == CPC pen. Index 16 is "transparent".
"""
import os
import re
import sys
import unicodedata

from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(ROOT, "tools"))
from font_data import G as FONT  # noqa: E402

ASSETS = os.path.join(ROOT, "assets")
BUILD = os.path.join(ROOT, "build")
TRANSPARENT = 16
ERAS = 5
GAMES_PER_ERA = 6
ERA_FILES = ["ERA82", "ERA86", "ERA90", "ERA95", "ERA00"]
TEXT_BASE = 0x5C00        # bank &C7; below it: the saved firmware RAM

# pen -> (firmware colour, expected RGB). Firmware colour n = 9*G + 3*R + B
# with each channel 0/1/2 -> 0/128/255.
PENS = [0, 1, 2, 3, 6, 15, 24, 26, 13, 4, 8, 20, 18, 16, 10, 12]
# firmware colour -> gate array hardware colour number
FW_TO_HW = [20, 4, 21, 28, 24, 29, 12, 5, 13, 22, 6, 23, 30, 0, 31, 14,
            7, 15, 18, 2, 19, 26, 25, 27, 10, 3, 11]
# HUD (Mode 1) pens 0..3: black, bright yellow, bright white, bright cyan
HUD_PENS = [0, 24, 26, 20]


def fw_rgb(fw):
    lvl = (0, 128, 255)
    g, r, b = fw // 9, (fw // 3) % 3, fw % 3
    return (lvl[r], lvl[g], lvl[b])


# ---------------------------------------------------------------- pixels ---
def load_indexed(name):
    path = os.path.join(ASSETS, name)
    im = Image.open(path)
    if im.mode != "P":
        sys.exit(f"{name}: expected an indexed PNG, got {im.mode}")
    pal = im.getpalette()
    for pen, fw in enumerate(PENS):
        got = tuple(pal[pen * 3:pen * 3 + 3])
        if got != fw_rgb(fw):
            sys.exit(f"{name}: palette entry {pen} is {got}, expected {fw_rgb(fw)} "
                     "-- re-run tools/make_sprites.lua")
    return im


def mode0_byte(p0, p1):
    """Two Mode 0 pens -> one screen byte (left pixel = p0)."""
    b = 0
    if p0 & 1: b |= 0x80
    if p0 & 2: b |= 0x08
    if p0 & 4: b |= 0x20
    if p0 & 8: b |= 0x02
    if p1 & 1: b |= 0x40
    if p1 & 2: b |= 0x04
    if p1 & 4: b |= 0x10
    if p1 & 8: b |= 0x01
    return b


def opaque(im, x0, y0, w, h):
    out = bytearray()
    for y in range(y0, y0 + h):
        for x in range(x0, x0 + w, 2):
            p0, p1 = im.getpixel((x, y)), im.getpixel((x + 1, y))
            if TRANSPARENT in (p0, p1):
                sys.exit(f"transparent pixel in opaque graphic at {x},{y}")
            out.append(mode0_byte(p0, p1))
    return out


def masked(im, x0, y0, w, h):
    """(mask, data) byte pairs; screen = (screen AND mask) OR data."""
    out = bytearray()
    for y in range(y0, y0 + h):
        for x in range(x0, x0 + w, 2):
            p0, p1 = im.getpixel((x, y)), im.getpixel((x + 1, y))
            mask = 0
            if p0 == TRANSPARENT:
                mask |= 0xAA
                p0 = 0
            if p1 == TRANSPARENT:
                mask |= 0x55
                p1 = 0
            out += bytes((mask, mode0_byte(p0, p1)))
    return out


# ------------------------------------------------------------------ text ---
GREEK_EXTRA = ["Γ", "Δ", "Θ", "Λ", "Ξ", "Π", "Σ", "Φ", "Ψ", "Ω", "€"]
GREEK_LIKE_LATIN = dict(zip("ΑΒΕΖΗΙΚΜΝΟΡΤΥΧ", "ABEZHIKMNOPTYX"))
CHAR_CODE = {chr(c): c for c in range(32, 96)}
for i, ch in enumerate(GREEK_EXTRA):
    CHAR_CODE[ch] = 96 + i
FONT_LAST = 96 + len(GREEK_EXTRA) - 1


def encode(text, where):
    out = bytearray()
    # drop accents / dialytika, then upper-case (final sigma -> Σ too)
    norm = "".join(c for c in unicodedata.normalize("NFD", text)
                   if not unicodedata.combining(c)).upper()
    for ch in norm:
        ch = GREEK_LIKE_LATIN.get(ch, ch)
        if ch not in CHAR_CODE:
            sys.exit(f"{where}: no glyph for {ch!r} in {text!r}")
        out.append(CHAR_CODE[ch])
    if len(out) > 40:
        sys.exit(f"{where}: longer than 40 characters: {text!r}")
    return out


def build_font():
    out = bytearray()
    for code in range(32, FONT_LAST + 1):
        ch = next((k for k, v in CHAR_CODE.items() if v == code), None)
        rows = FONT.get(ch)
        if rows is None:
            rows = [".....", ".###.", ".#.#.", ".#.#.", ".#.#.", ".###.", "....."]
        out.append(0)  # blank top row: keeps HUD line 160 at pen 0
        width = len(rows[0])
        for r in rows:
            assert len(r) == width in (5, 6), (ch, r)
            bits = int(r.replace("#", "1").replace(".", "0"), 2)
            if width == 5:
                out.append(((bits << 3) | (bits << 2)) & 0xFF)  # bold, 6 px wide
            else:
                out.append((bits << 2) & 0xFF)                  # hand-made 6 px
    return out


def build_strings(far_base):
    """-> (equ text, TEXT.BIN for bank &C7, far text for bank &C4 at far_base).

    Strings after the '@C4' line in strings.txt are stored in the sprite bank
    (&C4), behind the sprites, at far_base; the pointer table for every
    string stays in &C7, and get_str pages the right bank for the copy.

    A line whose ID is '+' adds a row to the string above it: a page of text
    under one id (string ids are a byte, and there are few left). The rows
    are stored one after the other, 0-terminated, English rows then Greek;
    get_row fetches row n."""
    ids, lines = [], []
    far_first = None
    path = os.path.join(ROOT, "src", "strings.txt")
    with open(path, encoding="utf-8") as f:
        for n, raw in enumerate(f, 1):
            line = raw.rstrip("\n")
            if not line.strip() or line.lstrip().startswith("#"):
                continue
            if line.strip() == "@C4":
                far_first = len(ids)
                continue
            parts = [p.strip() for p in line.split("|")]
            if len(parts) != 3:
                sys.exit(f"strings.txt:{n}: need 'ID | English | Greek'")
            row = (encode(parts[1], f"strings.txt:{n}"),
                   encode(parts[2], f"strings.txt:{n}"))
            if parts[0] == "+":
                if not lines:
                    sys.exit(f"strings.txt:{n}: a '+' row with no string above it")
                lines[-1].append(row)
                continue
            ids.append(parts[0])
            lines.append([row])
    # The text lives in extra RAM bank &C7 at TEXT_BASE (loaded by the BASIC
    # loader as TEXT.BIN): a table of (english, greek) pointers per string id,
    # then the 0-terminated strings.
    equ = ["; generated by tools/build_assets.py from src/strings.txt -- do not edit",
           f"TEXT_BASE equ #{TEXT_BASE:04X}   ; in bank &C7", ""]
    for i, name in enumerate(ids):
        equ.append(f"STR_{name} equ {i}")
    if far_first is None:
        far_first = len(ids)
    equ.append(f"STR_COUNT equ {len(ids)}")
    equ.append(f"STR_FAR_FIRST equ {far_first}   ; from here on the text is in bank &C4")
    blob = bytearray(len(ids) * 4)
    far = bytearray()
    if len(ids) > 255:
        sys.exit(f"{len(ids)} strings: ids are a byte and 255 is NO_MSG")
    def squeeze(data):
        # a run of 2-31 spaces is stored as one byte, its length (glyph codes
        # start at 32); get_str expands it again
        return re.sub(rb" {2,31}", lambda m: bytes([len(m.group())]), data)

    for i, rows in enumerate(lines):
        en = squeeze(b"\0".join(r[0] for r in rows))
        gr = squeeze(b"\0".join(r[1] for r in rows))
        for j, data in enumerate((en, gr)):
            if i < far_first:
                addr = TEXT_BASE + len(blob)
                blob += data + b"\0"
            else:
                addr = far_base + len(far)
                far += data + b"\0"
            blob[i * 4 + j * 2:i * 4 + j * 2 + 2] = addr.to_bytes(2, "little")
    if TEXT_BASE + len(blob) > 0x8000:
        sys.exit(f"text is {len(blob)} bytes: does not fit bank &C7 above TEXT_BASE")
    return "\n".join(equ) + "\n", blob, far


# ------------------------------------------------------------------ main ---
def main():
    os.makedirs(BUILD, exist_ok=True)

    tiles = load_indexed("tiles.png")
    tile_bytes = bytearray()
    n_tiles = tiles.width // 16
    for t in range(n_tiles):
        tile_bytes += opaque(tiles, t * 16, 0, 16, 16)
    open(os.path.join(BUILD, "tiles.bin"), "wb").write(tile_bytes)

    # sprite bank (&C4): cabinets, cursor, people
    bank = bytearray()
    equ = ["; generated by tools/build_assets.py -- do not edit",
           "; addresses are valid while RAM_SPRITES (&C4) is paged in at &4000", ""]

    def add_sheet(name, png, w, h):
        im = load_indexed(png)
        count = im.width // w
        size = (w // 2) * h * 2
        equ.append(f"GFX_{name} equ #{0x4000 + len(bank):04X}")
        equ.append(f"GFX_{name}_SIZE equ {size}")
        equ.append(f"GFX_{name}_W equ {w // 2}  ; bytes")
        equ.append(f"GFX_{name}_H equ {h}")
        equ.append(f"GFX_{name}_COUNT equ {count}")
        for i in range(count):
            bank.extend(masked(im, i * w, 0, w, h))

    add_sheet("ITEM", "items.png", 16, 32)
    add_sheet("PINBALL", "pinballs.png", 16, 32)
    add_sheet("CURSOR", "cursor.png", 16, 16)
    add_sheet("PERSON", "people.png", 8, 16)
    add_sheet("SIGN", "sign.png", 8, 8)
    equ.append(f"GFX_BANK_SIZE equ {len(bank)}")
    equ.append(f"TILE_COUNT equ {n_tiles}")
    # the far text (descriptions) shares the bank, behind the sprites
    equ_text, blob, far = build_strings(0x4000 + len(bank))
    equ.append(f"FAR_TEXT equ #{0x4000 + len(bank):04X}  ; {len(far)} bytes")
    bank += far
    if len(bank) > 0x4000:
        sys.exit(f"sprite bank + far text is {len(bank)} bytes, more than 16K")
    open(os.path.join(BUILD, "gfx1.bin"), "wb").write(bank)

    # era packs: 6 game cabinets each, streamed into bank &C5 from disc
    games = load_indexed("games.png")
    n_games = games.width // 16
    if n_games != ERAS * GAMES_PER_ERA:
        sys.exit(f"games.png has {n_games} cabinets, expected {ERAS * GAMES_PER_ERA}")
    for e, name in enumerate(ERA_FILES):
        pack = bytearray()
        for g in range(e * GAMES_PER_ERA, (e + 1) * GAMES_PER_ERA):
            pack.extend(masked(games, g * 16, 0, 16, 32))
        open(os.path.join(BUILD, name.lower() + ".bin"), "wb").write(pack)
    equ += ["", "; game cabinets: bank &C5, game id * GFX_GAME_SIZE from &4000",
            "GFX_GAME equ #4000", "GFX_GAME_SIZE equ 512", "GFX_GAME_W equ 8", "GFX_GAME_H equ 32",
            f"GAME_COUNT equ {n_games}", f"GAMES_PER_ERA equ {GAMES_PER_ERA}", f"ERAS equ {ERAS}",
            f"ERA_PACK_SIZE equ {GAMES_PER_ERA * 512}"]
    open(os.path.join(BUILD, "gfx_equ.asm"), "w").write("\n".join(equ) + "\n")

    # title picture: 160 screen lines of 80 bytes, loaded into bank &C6
    splash = load_indexed("splash.png")
    if splash.size != (160, 160):
        sys.exit("splash.png must be 160x160")
    open(os.path.join(BUILD, "splash.bin"), "wb").write(opaque(splash, 0, 0, 160, 160))

    open(os.path.join(BUILD, "font.bin"), "wb").write(build_font())
    open(os.path.join(BUILD, "strings_equ.asm"), "w").write(equ_text)
    open(os.path.join(BUILD, "text.bin"), "wb").write(blob)

    pal = ["; generated by tools/build_assets.py -- do not edit",
           "; gate array ink values (&40 | hardware colour) for pens 0..15",
           "ink_play:  db " + ",".join(f"#{0x40 | FW_TO_HW[fw]:02X}" for fw in PENS),
           "ink_hud:   db " + ",".join(f"#{0x40 | FW_TO_HW[fw]:02X}" for fw in HUD_PENS),
           f"FONT_FIRST equ 32", f"FONT_LAST equ {FONT_LAST}"]
    open(os.path.join(BUILD, "palette.asm"), "w").write("\n".join(pal) + "\n")

    print(f"assets: {n_tiles} tiles ({len(tile_bytes)} B), sprite bank {len(bank)} B, "
          f"font {FONT_LAST - 31} glyphs, text {len(blob)} B + {len(far)} B in &C4")


if __name__ == "__main__":
    main()
