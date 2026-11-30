# Arcade Tycoon: Ufadiko (Amstrad CPC 6128)

A business sim set in the Greek arcades (*ουφάδικα*) of Thessaloniki, 1982–2002.
You start with one small room near Kamara, buy cabinets, serve frappé, dodge police
raids and try to get rich before Law 3037/2002 bans electronic games. The game is in
English and Greek. See [plan_milestones](plan_milestones) for the full design.

Written in Z80 assembly for a real CPC 6128 (128 KB is required).

## Status

| Milestone | State |
|---|---|
| 1. Toolchain & skeleton engine | Done: build pipeline, Mode 0/Mode 1 raster split, 128K banking, double-buffer flip. Emulator launch targets added (`make run-rvm`, `make run-winape`) but not tried yet. |
| 2. Room renderer & tile engine | Done: 16×16 tile engine, Room 1 (walls, neon, posters, door, counter, cashier), cursor with buy/sell. |
| 3. Customer AI & core economy | Done: customers with a state machine and BFS pathfinding, tokens, machine wear and breakdowns, repairs, token pricing, monthly report. |
| 4–6 | Not started |

### How a month plays

1. **Prep (shop closed):** buy cabinets, sell them, repair worn ones, set the token
   (*marka*) price. Press **S** to open.
2. **Open:** one session is one month: 30 game days of 3 seconds each, about 90 seconds in
   all, or about 25 with fast forward. Customers come in at the door and queue at the till.
   The cashier swaps their drachmas for tokens. Each customer then walks to a free working
   machine (popular games get picked more often), plays one token after another, sometimes
   moves to a different machine, and leaves when out of tokens. If nothing is free, they
   wait, try again, and give up after three tries.
3. **Month report:** a full-screen page lists visitors, tokens sold, takings, rent,
   electricity (ΔΕΗ), the cashier's wage, repairs, and profit or loss. Bills come out of
   your cash. If you can't pay them, your cash drops to zero and the bank stops your
   credit. Press SPACE to start the next month's prep.

**Numbers (1982):** you start with 750.000 GRD, and the starter cabinets cost
160.000–220.000. Tokens start at 20 GRD and can be set from 10 to 50 in steps of 5. Cheaper
tokens bring visitors in faster; dearer ones make each visit pay more. Rent is
30.000/month, electricity 3.000 per machine, and the cashier's wage 25.000. Each customer
on screen counts as **25 real visitors** (`CROWD` in `src/cust.asm`), so the shop doesn't
look overcrowded but the month's money still adds up. One play in four wears a machine down
by 1%. At 0% it breaks and gets an out-of-order sign. A repair costs 1/200 of the machine's
price per 1% of wear, so fixing a dead machine costs half its price. Two cabinets earn
roughly 125–145.000 GRD a month.

## Building

You need `rasm` (3.x), `iDSK`, `python3` with Pillow, and GNU make.

```bash
make
```

The output is `build/ufadiko.dsk`. On the CPC (or an emulator set to a 6128):

```
RUN"UFADIKO
```

### Controls

| Action | Keys |
|---|---|
| Move cursor | Cursor keys, joystick, or Q/A/O/P |
| Buy the selected cabinet | SPACE, RETURN, COPY, fire 1 |
| Sell the cabinet under the cursor (half price back) | DEL, CLR |
| Next cabinet | TAB, fire 2 |
| Pick a cabinet directly | 1–4 |
| Repair the cabinet under the cursor | R |
| Token price −5 / +5 GRD | `,` / `.` |
| Open the shop | S |
| Fast forward (shop open) | SPACE |
| Next month (on the report) | SPACE |
| English / Greek (any time, also on the report) | L |

The cursor is green on a free floor cell and red where you cannot build (walls, counter,
the cashier, and the walkway cells kept clear at the door and the token queue).

## Testing

```bash
make test
```

This boots the disk in the headless CPC 6128 emulator at `~/cpcemu` (override with
`CPCEMU=/path`) and types `RUN"UFADIKO`. It then plays a scripted session and checks the
game's memory at each step:

* building: buy, buy, blocked cell, sell, switch to Greek;
* a month: customers come in, reach a machine and play; cash goes up; fast forward works;
  the report page appears with the correct bills;
* a machine that was set to break down does break and shows up in the report;
* February: the split screen comes back, the monthly counters reset, a full repair costs
  90.000, and the token price stays between 10 and 50;
* timing: the Mode 0/Mode 1 split lands cleanly between lines 159 and 161, the idle loop
  runs at 50 fps, and so does the open shop with a few customers.

Screenshots go to `build/shots/`. With the shop full (8 customers) the game draws at
about 25 fps. The simulation counts frames, not loops, so game time runs at the same speed
either way.

`python3 tools/test_headless.py --split` runs only the split check. Use it if you change
anything in the interrupt handler.

To run it in a normal emulator:

```bash
make run-rvm
```

```bash
make run-winape WINAPE=/mnt/c/path/to/WinAPE.exe
```

## Graphics: Aseprite

All the art is made in Aseprite. The pixel maps live in
[tools/make_sprites.lua](tools/make_sprites.lua), so the art can be rebuilt and reviewed
as text. The script writes `assets/*.aseprite` (to edit by hand) and `assets/*.png` (what
the build reads).

* Each sprite is **indexed** with the 16-colour game palette, so a pixel's palette index
  *is* its CPC pen number. Index 16 means transparent.
* Run it through the Aseprite MCP server with `run_lua_script`:
  `ASSETS="<repo>\\assets" dofile("<repo>\\tools\\make_sprites.lua")`. If Aseprite runs on
  the Windows side, use `\\wsl.localhost\Ubuntu\...` paths. You can also run it in batch
  mode with `make sprites`.
* `tools/build_assets.py` checks every PNG's palette against the game palette, then turns
  the PNGs into Mode 0 bytes. Tiles are stored opaque. Sprites are stored as mask/data
  pairs.

| Sheet | Size | Contents |
|---|---|---|
| `tiles` | 13 × 16×16 | carpet ×2, brick wall, pink/cyan neon, poster, skirting, side walls, front wall, door, counter ×2 |
| `cabinets` | 4 × 16×32 | Uzay Marauders, Puck-Makis, Gaidaros Kong, Galaxias '82 |
| `cursor` | 2 × 16×16 | valid (green) and blocked (red) |
| `people` | 10 × 8×16 | cashier; 3 customer types × (walk, walk, back view while playing) |
| `sign` | 8×8 | "out of order" note for broken cabinets |

Mode 0 pixels are about 1.7× wider than they are tall, so the art is drawn squashed on
purpose.

## Text and languages

All text is in [src/strings.txt](src/strings.txt) as `ID | English | Greek`. The build
upper-cases it, drops Greek accents, and maps Greek capitals that look like Latin letters
(Α, Β, Ε, …) to the Latin glyphs. The 10 Greek capitals with no Latin look-alike
(Γ Δ Θ Λ Ξ Π Σ Φ Ψ Ω) and `€` have their own glyphs in
[tools/font_data.py](tools/font_data.py). The font is an original 5×7 design, made bold
to 6 px at build time. A few glyphs with tight diagonals (Δ Λ Φ Ψ Ω) are drawn 6 px wide
by hand instead, because bolding would fill in their gaps. Lines longer than 40 characters
fail the build.

## How it works

### Memory map (once running)

| Address | Contents |
|---|---|
| `&0000-&003F` | `&0038` = `JP irq` (firmware is switched off) |
| `&0040-&3FFF` | engine code and data (about 10K), variables (about 2.6K), stack |
| `&4000-&7FFF` | bank window: `&C4` sprites · `&C5` database (Milestone 5) · `&C6` background copy |
| `&8000-&BFFF` | screen B |
| `&C000-&FFFF` | screen A |

The BASIC loader ([src/loader.bas](src/loader.bas)) pages in bank `&C4`, loads
`GFX1.BIN` into it, then loads `ENGINE.BIN` at `&4000` and calls it. A small stub switches
off the ROMs and the firmware, copies the engine down to `&0040`, and starts it. The stub
checks for the extra 64 KB and stops with a red border on a 64K machine.

**One change from the plan:** the plan put the back buffer in bank 3. The CRTC can only
display base RAM, so both screens live in base RAM (`&8000`/`&C000`) and are flipped with
R12. Bank 3 (`&C6`) holds a clean copy of the playfield instead (tiles, cabinets and
staff). Anything that moves is erased by copying that background back over it. Adding
customers in Milestone 3 works the same way.

### Raster split

The gate array raises 6 interrupts a frame, 52 lines apart. The handler
([src/main.asm](src/main.asm)) finds the VSYNC one by reading PPI port B. At that point
it sets Mode 0 and the playfield inks. On the 4th interrupt after it (around line 138),
it waits until just past line 159, then sets Mode 1 and loads HUD inks into pens 1–3.
Lines 159 and 160 are pen 0 (black) in both palettes, so the switch is invisible. The
wait was measured in the emulator: the delay that works ranges over about 90 µs, and the
code uses the middle of that range. Milestone 6 will run the music player during this
wait instead of looping.

### Rendering

The room is 10×10 cells of 16×16 pixels, filling the 160×160 playfield. When a cabinet
is bought or sold, `render_column` redraws that one column into the background bank: tiles
first, then objects from top to bottom, so cabinets in front overlap the ones behind.
Each column has a "dirty" bit for each screen buffer, and a dirty column is copied to the
screen being drawn. The HUD is drawn into one buffer, then copied into the other on the
next frame.

Each frame, the screen being drawn is first cleaned: every rectangle it showed last time
(the cursor and the customers) is copied back from the background bank. Then customers are
drawn back to front, sorted by their y position. If a cabinet stands just in front of a
customer (its footprint is the row below their feet), the cabinet is drawn again over them,
so people walking behind a cabinet are hidden by it.

The month report is a full Mode 1 page. A `full_hud` flag tells the interrupt handler to
leave the whole frame in Mode 1. It is switched on and off together with a buffer flip, so
the change never shows mid-frame.

### Pathfinding

When a customer picks a destination, it does a breadth-first search outward from the goal
across the 10×10 grid. This gives a distance field: 100 bytes per customer, rebuilt once
per trip, which takes a few milliseconds. At each cell centre the customer steps to the
neighbour one step closer to the goal. Customers can walk on floor and door tiles and on
the walkway cells. Cabinets block them and are played from the cell in front. A cabinet
whose front cell is blocked never gets picked, and if a destination can't be reached at
all, the customer leaves.

## Project layout

```
Makefile                 build, test, emulator targets
plan_milestones          design document and roadmap
assets/                  Aseprite sources (.aseprite) and exports (.png)
src/main.asm             boot stub, init, interrupt / raster split
src/hw.asm               hardware constants, RAMCFG macro
src/screen.asm           double buffer, addressing, blitters
src/keyboard.asm         matrix scan, key/joystick mapping, auto-repeat
src/math.asm             32-bit add/sub/halve, number formatting
src/text.asm             Mode 1 HUD text, language lookup
src/room.asm             Room 1 map, objects, static-layer renderer
src/path.asm             walkable map, BFS distance fields
src/cust.asm             customer state machine, movement, drawing, occlusion
src/sim.asm              open month: clock, arrivals, costs, month report page
src/game.asm             main loop, prep input (buy/sell/repair/price), HUD
src/vars.asm             variables
src/strings.txt          English / Greek text
src/loader.bas           BASIC loader
tools/make_sprites.lua   pixel art (run by Aseprite)
tools/build_assets.py    PNG/font/text -> CPC data
tools/font_data.py       5×7 font
tools/test_headless.py   automated boot + play test
```
