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
| 4. Staff, food & underground | Done: secret basement with froutakia and video poker, kantina with frappé/bougatsa stock and customer thirst/hunger, electrician AI, guard, lookout, heat and police raids. |
| 5. 20-year progression & disk streaming | Done: 30 games in 5 eras, era packs streamed from the disc, inflation 1982–2002, popularity decay and second-hand prices, EuroBasket '87 and the 1997 tourists, title page, save/load to the disc. |
| 6. Audio, polish & balancing | Not started |

### How a month plays

1. **Prep (shop closed):** buy cabinets, sell them, repair worn ones, set the token
   (*marka*) price, dig the basement, hire staff, stock the kantina. Press **S** to open.
2. **Open:** one session is one month: 30 game days of 3 seconds each, about 90 seconds in
   all, or about 25 with fast forward. Customers come in at the door and queue at the till.
   The cashier swaps their drachmas for tokens. Each customer then walks to a free working
   machine (popular games get picked more often), plays one token after another, sometimes
   moves to a different machine, and leaves when out of tokens. If nothing is free, they
   wait, try again, and give up after three tries. Playing makes customers thirsty and
   hungry. They then walk to the kantina for a frappé or a bougatsa, or go home if
   there is none.
3. **Month report:** a full-screen page lists visitors, tokens sold, takings, rent,
   electricity (ΔΕΗ), wages, kantina sales, froutaki takings, supplies, repairs,
   fines and fakelakia, and profit or loss. Bills come out of your cash. If you can't pay them, your cash drops to zero and the bank stops your
   credit. Press SPACE to start the next month's prep.

**Numbers (1982):** you start with 750.000 GRD, and the starter cabinets cost
160.000–220.000. Tokens start at 20 GRD and can be set from 10 to 50 in steps of 5. Cheaper
tokens bring visitors in faster; dearer ones make each visit pay more. Rent is
30.000/month, electricity 3.000 per machine, and the cashier's wage 25.000. Each customer
on screen counts as **25 real visitors** (`CROWD` in `src/custai.asm`), so the shop doesn't
look overcrowded but the month's money still adds up. One play in four wears a machine down
by 1%. At 0% it breaks and gets an out-of-order sign. A repair costs 1/200 of the machine's
price per 1% of wear, so fixing a dead machine costs half its price. Two cabinets earn
roughly 125–145.000 GRD a month.

### The basement, the staff and the police

* **U** digs a secret basement behind a curtain in the back right corner (350.000 GRD,
  plus 10.000 extra rent a month). The stairs cell, the landing in front of it and the
  guard post next to it must be empty first. **V** switches the view between the two
  floors, during prep and while the shop is open.
* **Froutakia** (100.000) and **video poker** (140.000) can only go in the basement.
  Each play brings in 100 GRD × 25 visitors, far more than a token, but also raises the
  **heat** (shown as a gauge while the shop is open). Heat cools by 4 a day.
* **Kantina** (120.000, ground floor): **F** orders 10 frappés (5.000), **B** orders 10
  bougatses (7.500). They sell for 50 and 80 GRD a portion (×25).
* **Staff**, each hired or fired with one key, wages paid monthly:
  * **E** electrician (30.000): waits at his bench and walks to any machine below 25%,
    basement included, to fix it (5.000 parts each time).
  * **G** guard (28.000, needs the basement): stands at the stairs and keeps kids out.
    Without him, a kid sometimes sneaks down to the froutakia, and that adds a lot of
    heat.
  * **T** lookout (15.000): stands in the doorway and gives you 6 seconds' warning of a
    raid instead of 1.5.
* **Police raids:** above 80 heat, each day carries a chance of a raid. The border
  flashes red and blue, and you can:
  * press **H** to hide the machines (the basement stays shut for the rest of the
    month);
  * press **B** to pay a 100.000 fakelaki (heat halves);
  * or do nothing: when the police get in, you pay a 250.000 fine, every gambling
    machine is taken, and the shop closes for the rest of the month.

### Twenty years: the catalogue, inflation and events

The game runs from January 1982 to 2002. The catalogue has **30 satirical cabinets**
(*Uzay Marauders*, *Souvlaki Fighter*, *Mortal Kombos*, *Zeibekiko Revolution*, *Pro
Evolution Frappé*, …) in five eras, and each one appears in the shop in its release month.
**TAB** steps through what is out for the floor in view, and the HUD shows a one-line
description of each game.

| Era | From | Games | Style |
|---|---|---|---|
| 1 | 1982 | Uzay Marauders … Saranta-Podarousa | upright cabinets |
| 2 | 1986 | Souvlaki Fighter … Tetrakis | sit-down racers, beat 'em ups |
| 3 | 1990 | Final Fasaria … Samouraki Showdown | the fighting-game boom |
| 4 | 1995 | Tekes 3 … Trelo Taxi | 3D, light guns, dance mats |
| 5 | 2000 | Kafeneio Strike … Pro Evolution Frappé | LAN PCs |

* **Era packs:** each era's cabinet sprites are a 3 KB file on the disc (`ERA82.BIN`,
  `ERA86.BIN`, `ERA90.BIN`, `ERA95.BIN`, `ERA00.BIN`). When a new era begins (and after
  a new game or a load), the packs that are due are streamed into bank `&C5` behind a
  "loading" page. The HUD announces the new era.
* **Inflation:** prices of new cabinets are in the drachmas of their release year.
  Everything else (rent, wages, electricity, snacks, bets, customers' budgets, fines,
  bribes, parts) is a 1982 amount scaled by a consumer price index (1982 = 10, 1986 = 21,
  1990 = 38, 1995 = 72, 2000 = 91). Token prices are what you set, so a 20 GRD token in
  1995 buys a customer far fewer plays.
* **Ageing:** a game's popularity drops by one point after one year, three years, five
  years and eight years. A cabinet that has been out for four years or more sells
  second-hand at half its price.
* **Events:** in the second half of 1987, after Greece won EuroBasket '87, the
  basketball games are everybody's favourite, and players buy two extra tokens on them.
  All through 1997 (Thessaloniki, European Capital of Culture), tourists spend half as
  much again.

### Saving and loading

The title page offers **1** new game, **2** load the saved game, and **L** for the other
language. During prep, **W** saves the game to `UFADIKO.SAV` on the disc in the drive
(625 bytes: both floors, machine conditions, cash, date, prices, staff, stock,
heat and language). There is one save slot, and the last save replaces it.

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
| Buy the selected item | SPACE, RETURN, COPY, fire 1 |
| Sell the item under the cursor (half price back) | DEL, CLR |
| Next item for this floor | TAB, fire 2 |
| Pick an arcade cabinet directly | 1–4 |
| Repair the machine under the cursor | R |
| Token price −5 / +5 GRD | `,` / `.` |
| Dig the secret basement | U |
| Look at the other floor (any time) | V |
| Hire / fire electrician, guard, lookout | E / G / T |
| Order frappé / bougatsa for the kantina | F / B |
| Open the shop | S |
| Save the game (prep) | W |
| Fast forward (shop open) | SPACE |
| Police coming: hide the machines / pay a fakelaki | H / B |
| Next month (on the report) | SPACE |
| English / Greek (any time, also on the report and title page) | L |
| Title page: new game / load | 1 / 2 |

The help line at the bottom of the prep screen cycles through four pages of keys.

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
* the basement: digging, froutakia and a video poker downstairs, a kantina with stock
  upstairs, hiring all three staff. With the shop open, the electrician fixes a worn
  machine, the kantina and the froutakia take money, and a raid is hidden with H.
  Then a month with a fakelaki, followed by a raid that gets through (fine and
  confiscation);
* twenty years: December 1985 rolls over into 1986. The `ERA86.BIN` pack is streamed into
  bank `&C5` next to the 1982 one, the price index goes to 21, a 1982 cabinet costs half
  and a 1986 release full price. Then the game is saved with W, the written disc image is
  booted on a fresh machine, and Load restores the cash, date, machines and era packs;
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
| `tiles` | 21 × 16×16 | carpet ×2, brick wall, pink/cyan neon, poster, skirting, side walls, front wall, door, counter ×2; stairs down, curtain; basement stone walls ×2, dark floor ×2, front wall, stairs up |
| `games` | 30 × 16×32 | every arcade game, in five styles (upright, sit-down, light gun, dance mat, PC desk), each with its own screen picture and colours; cut into the five era packs |
| `items` | 3 × 16×32 | kantina, froutaki, video poker |
| `cursor` | 2 × 16×16 | valid (green) and blocked (red) |
| `people` | 15 × 8×16 | cashier; 3 customer types and the electrician × (walk, walk, back view); guard; lookout |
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
| `&0040-&3FFF` | low engine code and data (about 7K: interrupt, screen, drawing, rendering, disc access), variables (about 2K), stack |
| `&4000-&7FFF` | bank window: `&C4` sprites · `&C5` the game cabinets (era packs) · `&C6` background copy · `&C7` firmware copy and text · or, with the plain map paged in, base RAM holding the font, the high engine code (game, simulation, customers, calendar, title; about 6.5K) and the pathfinding buffers |
| `&8000-&BFFF` | screen B |
| `&C000-&FFFF` | screen A |

The BASIC loader ([src/loader.bas](src/loader.bas)) loads `GFX1.BIN` into bank `&C4`
and `TEXT.BIN` (both languages, about 7.5K) into bank `&C7`, then loads `ENGINE.BIN` at
`&4000` and calls it. A small stub copies the firmware's RAM away (see below), switches
off the ROMs and the firmware, copies the low engine down to `&0040`, and starts it. The
engine checks for the extra 64 KB and stops with a red border on a 64K machine.

The font, the high half of the engine and the large pathfinding buffers live in base RAM
at `&4000` and above. BASIC loads them there as part of `ENGINE.BIN`, and they stay put
while the low half is copied down. That address range is also the bank window, so the
rule is: code that pages a bank in lives below `&4000`, touches only data below `&4000`
while the bank is in, calls nothing above `&4000`, and pages the plain map back before
it returns.

### Disc access: the firmware sandwich

The game runs with the firmware switched off, but streaming era packs and saving need
AMSDOS. Before the boot stub takes the machine over, it copies the firmware's RAM
(`&A600-&BFFF`), the restart vectors at `&0000` and the firmware's BC' (where it keeps
the gate array state) into bank `&C7`. To read or write a file,
[src/disk.asm](src/disk.asm):

1. shows a "loading"/"saving" page on screen A and spins the drive motor up on its own
   frame clock (the firmware's timers are stopped, and AMSDOS would wait on them for
   ever);
2. puts the firmware copy back over screen B, restores BC', clears AF' (the firmware's
   "inside an interrupt" flag), switches AMSDOS's error messages off, and enables
   interrupts under the firmware;
3. runs a short job that calls the normal `CAS IN`/`CAS OUT` jumpblock (cabinets go
   straight into bank `&C5`);
4. copies the firmware RAM away again (AMSDOS has changed it), and takes the machine back:
   our interrupt handler, ROMs off, motor off, our inks. Screen B is then redrawn.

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

The two floors form one 200-cell world: rows 0–9 are the ground floor and rows 10–19 the
basement. They connect only at the stairs: the two stairs cells count as neighbours in the
search, and stepping from one to the other jumps the walker to the other floor.

When a customer or the electrician picks a destination, it does a breadth-first search
outward from the goal across the grid. This gives a distance field of 200 bytes (one per
cell, across both floors), rebuilt once per trip in a few milliseconds. At each cell
centre the walker steps to the neighbour one step closer to the goal. Customers can walk on floor and door tiles and on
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
src/items.asm            what can be built: release month, kind, floor, price, popularity, repairs
src/room.asm             both floors: maps, digging, objects, static-layer renderer
src/draw.asm             per-frame drawing: erase lists, cursor, customers, occlusion
src/disk.asm             firmware sandwich: era packs, save and load files
src/path.asm             walkable map, BFS distance fields
src/custai.asm           customers and electrician: state machines, movement, money
src/sim.asm              open month: clock, arrivals, heat, raids, month report page
src/events.asm           calendar: inflation, eras, EuroBasket '87, 1997 tourists
src/title.asm            title page, loading pages, save/load
src/game.asm             main loop, prep input (buy/sell/repair/price/save), HUD
src/vars.asm             variables
src/strings.txt          English / Greek text
src/loader.bas           BASIC loader
tools/make_sprites.lua   pixel art (run by Aseprite)
tools/build_assets.py    PNG/font/text -> CPC data
tools/font_data.py       5×7 font
tools/test_headless.py   automated boot + play test
```
