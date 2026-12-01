# Arcade Tycoon: Ufadiko (Amstrad CPC 6128)

A business sim set in the Greek arcades (*ουφάδικα*) of Thessaloniki, 1982–2002.
You start with one small room near Kamara, buy cabinets, serve frappé, dodge police
raids and try to get rich before Law 3037/2002 bans electronic games. The game is in
English and Greek. See [plan_milestones](plan_milestones) for the full design.

Written in Z80 assembly for a real CPC 6128 (128 KB is required).

**Manuals:** [English](docs/manual_en.md) ([PDF](docs/manual_en.pdf)) ·
[Ελληνικά](docs/manual_gr.md) ([PDF](docs/manual_gr.pdf)). `make docs` takes their
screenshots again (in both languages, in the headless emulator) and prints the PDFs
with a headless Chrome or Edge; `make manuals` only prints the PDFs.

## Status

| Milestone | State |
|---|---|
| 1. Toolchain & skeleton engine | Done: build pipeline, Mode 0/Mode 1 raster split, 128K banking, double-buffer flip. Tested in CPCEC on all five CRTC types (`make cpcec`); launch targets for CPCEC, RetroVirtualMachine and WinAPE. |
| 2. Room renderer & tile engine | Done: 16×16 tile engine, Room 1 (walls, neon, posters, door, counter, cashier), cursor with buy/sell. |
| 3. Customer AI & core economy | Done: customers with a state machine and BFS pathfinding, tokens, machine wear and breakdowns, repairs, token pricing, monthly report. |
| 4. Staff, food & underground | Done: secret basement with froutakia and video poker, kantina with frappé/bougatsa stock and customer thirst/hunger, electrician AI, guard, lookout, heat and police raids. |
| 5. 20-year progression & disk streaming | Done: 30 games in 5 eras, era packs streamed from the disc, inflation 1982–2002, popularity decay and second-hand prices, EuroBasket '87 and the 1997 tourists, title page, save/load to the disc. |
| 6. Audio, polish & balancing | Done: Arkos Tracker AKG music (three original tunes) and sound effects from the interrupt, police siren, title picture of Thessaloniki, the euro in 2002, Law 3037/2002 and the ending with a final rating, a 20-year balance pass. |
| After the plan | Done: choosing the first three cabinets, four ground-floor rooms, toast and Amita Motion at the kantina, decor and air quality, a second cashier, kagoures, three kinds of breakdown, the digital barbouti. |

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

**Numbers (1982):** you start with 750.000 GRD. A new game opens on a page with the four
1982 cabinets (160.000–220.000 each): **1–4** picks three of them and SPACE installs them
in the first room and pays for them, which leaves about 150.000. Tokens start at 20 GRD and can be set from 10 to 250 (in steps of 5, then
10 above 50 and 25 above 100). Cheap tokens bring visitors in faster but mean more plays,
so more wear. Rent is 30.000/month, electricity 3.000 per machine, and the cashier's wage
25.000. The screen holds at most eight customers, and each one stands for a **crowd** of
real visitors that grows with the shop's appeal (the popularity of its working machines
added up, / 6, plus one for each neon sign and poster): crowd = 5 + 10 × appeal, up to 205. Two new 1982 cabinets give a crowd of
25; a floor full of new releases is a much busier shop; a few faded old cabinets draw almost
nobody. One play in four wears a machine down by 1%. At 0% it breaks and gets an
out-of-order sign. A repair costs 1/200 of the machine's price today per 1% of wear, so
fixing a dead machine costs half its price. Two cabinets earn roughly 150.000 GRD a month,
four about 300.000.

### Growing the shop

* **More rooms (X):** the ground floor is four rooms. You start in the front left one;
  the others are locked and can't be built on. **X** with the cursor in a locked room
  knocks the wall down and rents it (300.000 × the price index, plus 10.000 a month). The
  front right and back left rooms open onto the first one; the back right room needs both
  of them, and the basement stairs are in it.
* **The kantina** also sells **toast** (**K**, 10 for 10.000, 100 GRD a portion) and
  **Amita Motion** juice (**J**, 10 for 3.750, 40 GRD). A frappé keeps a player going:
  they buy four more tokens on the spot. Customers who come in during the morning are
  hungry, so the bougatsa (and the toast) sells best early in the day.
* **Decor and amenities (D):** a page of four things to buy, at 1982 prices × the price
  index:

  | Item | Levels | Price | Effect |
  |---|---|---|---|
  | Ashtrays | 1 | 30.000 | no more cigarette burns: without them, a smoker's play now and then costs a machine 1% |
  | Exhaust fans | 2 | 80.000 | the smoke clears faster |
  | Neon signs | 2 | 150.000 | +1 appeal each, and they light up on the back wall |
  | Posters | 2 | 40.000 | +1 appeal each, also on the back wall |

  Every grown-up's play adds a puff of smoke. The air quality (shown on the decor page and
  in the month report) is 100% minus half the smoke; each day 6 points of smoke clear, and
  10 more for each fan level. Below 50% air the kids turn round at the door.
* **The till:** customers who arrive while three are already waiting go home. **C** hires
  a second cashier (20.000 a month) who stands behind the counter, and the two of them
  serve nearly three times as fast.
* **Kagoures:** one grown-up in eight is a *kagouras*. Now and then when he loses he
  kicks the machine (5% wear, and it can break it outright). A guard throws them out at
  the door.
* **Running low:** when a snack is down to its last three portions, and again when
  it runs out, the message line says so with the key that orders more (*FRAPPE RUNNING
  LOW! F: ORDER MORE*). F, B, K and J order while the shop is open too (B pays the
  fakelaki instead while the police are on the way), and anything still low at the end
  of the month is the first message of the next prep.
* **Breakdowns** come in three kinds: a snapped joystick, a jammed coin slot or a burnt-out
  monitor.

### The basement, the staff and the police

* **U** digs a secret basement behind a curtain in the back right corner (350.000 GRD,
  plus 10.000 extra rent a month). The stairs cell, the landing in front of it and the
  guard post next to it must be empty first. **V** switches the view between the two
  floors, during prep and while the shop is open.
* **Froutakia** (100.000), **video poker** (140.000) and, from 1985, the **digital
  barbouti** (180.000, dice, the players' favourite) can only go in the basement.
  Each play brings in 100 GRD × 25 visitors, far more than a token, but also raises the
  **heat** (shown as a gauge while the shop is open). Heat cools by 4 a day.
* **Kantina** (120.000, ground floor): **F** orders 10 frappés (5.000), **B** orders 10
  bougatses (7.500). They sell for 50 and 80 GRD a portion (×25).
* **Staff**, each hired or fired with one key, wages paid monthly:
  * **E** electrician (30.000): waits at his bench and walks to any machine below 25%,
    basement included, to fix it (5.000 parts each time).
  * **G** guard (28.000): keeps the kagoures out at the door; once the basement is dug
    he stands at the stairs and keeps kids out. Without him, a kid sometimes sneaks down
    to the froutakia, and that adds a lot of heat.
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

* **Pinballs (*fliperakia*):** ten pinball machines come out over the same twenty years,
  three to five years apart, from *Kamaki* (1982) and *Bouzouki Nights* (1983) through
  *Laiki Agora* (1988), *Derby Night* (1990) and *Kafetzou* (1994) to *Ouzo Overdrive*
  (1997) and *Millennium Bug* (1999). They play for tokens like the video games, but they
  are mechanical: their popularity fades at half the speed, and they wear out twice as
  fast (one play in two costs 1%), so an electrician pays for himself.

  | Pinball | Out | Price |
  |---|---|---|
  | Kamaki | 1982 | 200.000 |
  | Bouzouki Nights | 1983 | 230.000 |
  | Periptero | 1985 | 260.000 |
  | Frappe Frenzy | 1987 | 520.000 |
  | Laiki Agora | 1988 | 560.000 |
  | Derby Night | 1990 | 1.300.000 |
  | Koumbaros Family | 1992 | 1.800.000 |
  | Kafetzou | 1994 | 2.100.000 |
  | Ouzo Overdrive | 1997 | 2.600.000 |
  | Millennium Bug | 1999 | 3.000.000 |
* **Era packs:** each era's cabinet sprites are a 3 KB file on the disc (`ERA82.BIN`,
  `ERA86.BIN`, `ERA90.BIN`, `ERA95.BIN`, `ERA00.BIN`). When a new era begins (and after
  a new game or a load), the packs that are due are streamed into bank `&C5` behind a
  "loading" page. The HUD announces the new era.
* **Inflation:** prices of new cabinets are in the drachmas of their release year.
  Everything else (rent, wages, electricity, snacks, bets, customers' budgets, fines,
  bribes, parts) is a 1982 amount scaled by a consumer price index (1982 = 10, 1986 = 21,
  1990 = 38, 1995 = 72, 2000 = 91). Token prices are what you set, so a 20 GRD token in
  1995 buys a customer far fewer plays.
* **Ageing:** a game's popularity (1–8) drops by 1 after a year, 2 after three years, 4
  after five and 6 after eight (never below 1). A cabinet that has been out for four years
  or more sells second-hand at half its price.
* **Prices:** a cabinet costs what it cost in its release year: 160.000–250.000 GRD in
  1982–84, around 500.000 in the late 80s, 1–3 million in the 90s (the sit-downs, light
  guns and dance stages most). The kantina and the gambling machines cost their 1982 price
  times the price index.
* **Events:** in the second half of 1987, after Greece won EuroBasket '87, the
  basketball games are everybody's favourite, and players buy two extra tokens on them.
  All through 1997 (Thessaloniki, European Capital of Culture), tourists spend half as
  much again.
* **2002:** from January every amount is shown in euros and cents (1 € = 340,75 GRD; the
  game keeps counting in drachmas and converts for display). In June the HUD reports that
  parliament is debating a ban on electronic games; July is the last month.

### The end: Law 3037/2002

After the July 2002 report the law bans electronic games in public places and the shop
closes for good. A summing-up page shows the money you started with, the visitors of
twenty years, your fortune in euros, and what the papers call you:

| Fortune | Title |
|---|---|
| under 2.000 € | Bankrupt – back to the village |
| 2.000 € | A small-time operator |
| 100.000 € | The King of Kamara |
| 500.000 € | Tycoon of Thessaloniki |
| 2.000.000 € | An Arcade Legend |

Then the title picture comes back (reloaded from the disc) with THE END, and SPACE goes
back to the title page for a new game.

**Balance.** [tools/balance.py](tools/balance.py) is a month-by-month model of the twenty
years with the game's rules and numbers measured in the emulator. With the current numbers,
two cabinets bought in 1982 and never replaced fade out and go bankrupt in the 90s; four
cabinets kept fresh end as Tycoon of Thessaloniki (about 600.000 €); a full floor with a
basement and a kantina reaches Arcade Legend. It ignores raids and fines, so real games end
a little lower.

### Music and sound

The music is played by the **Arkos Tracker AKG player** ([src/playerakg.asm](src/playerakg.asm),
by Targhan/Arkos, from the Arkos Tracker 3 distribution, unmodified), fifty times a
second from the VSYNC interrupt. There are three original tunes, written as text in
[tools/music.py](tools/music.py), which compiles them to AKG song data
(`build/music.asm`) and the player configuration that goes with it:

* **Kamara**, the title tune: a hasapiko in D hijaz, bouzouki over an oom-pah bass;
* **Ufadiko 1984**, the radio in the shop: synth pop in A minor with drums;
* **Teleia**, the ending: the title melody, slow.

A song exported from Arkos Tracker 3 (AKG, as source) can replace `build/music.asm`, as long
as it keeps the subsongs in the same order. `python3 tools/render_music.py` records the
tunes from the emulator's sound chip into `build/music_*.wav`.

Sound effects play on channel C, written after the player on the same interrupt so they
have the last word: coins at the till, a ka-ching when you buy, a falling tone when you
sell, a buzz for anything refused, a ratchet for repairs, a bwoop when a machine breaks, a
rumble for digging, a ding-dong for news and saving, a whoosh for hiding the machines, a
crash when the police raid, and now and then an arcade bleep from the floor. While the
police are on the way, a two-tone siren replaces the drums. **M** switches the radio on
and off (effects stay on).

The keyboard is read through the same chip (PSG port A), so the keyboard scan runs with
interrupts off, and the firmware sandwich silences the chip while the disc is in use.

### Saving and loading

`RUN"UFADIKO` shows the Revive8bit screen while the game loads (SPACE skips the ten
seconds it stays up). The title page shows Thessaloniki's waterfront at dusk and offers
**1** new game, **2** load the saved game, **L** for the other language and **M** for the
music, signed REVIVE8BIT - 2026 - VASPER. During prep, **W** saves the game to
`UFADIKO.SAV` on the disc in the drive (638 bytes: both floors, machine conditions, cash,
date, prices, rooms, staff, stock, decor, smoke, heat, visitors so far and language). There is one save slot, and the last save replaces it.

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
| Buy the selected item | SPACE, COPY, fire 1 |
| Sell the item under the cursor (half price back) | DEL, CLR |
| Next item for this floor | TAB, fire 2 |
| Pick an arcade cabinet directly | 1–4 |
| Repair the machine under the cursor | R |
| Token price −5 / +5 GRD | `,` / `.` |
| Dig the secret basement | U |
| Look at the other floor (any time) | V |
| Hire / fire electrician, guard, lookout, second cashier | E / G / T / C |
| Order frappé / bougatsa / toast / juice for the kantina | F / B / K / J |
| Knock down a wall, rent the next room | X |
| Decor and amenities page (buy with 1–4) | D |
| Open the shop | S |
| Save the game (prep) | W |
| Radio on / off (any time) | M |
| Fast forward (shop open) | SPACE |
| Police coming: hide the machines / pay a fakelaki | H / B |
| Next month (on the report) | SPACE |
| English / Greek (any time, also on the report and title page) | L |
| Title page: new game / load | 1 / 2 |
| Help: every key on one page (any screen) | f1 (keypad) |
| Menu of what can be done now (shop, prep or open) / close it | RETURN or ENTER / ESC |
| Starter page: choose three cabinets / go | 1–4 / SPACE |

The help line at the bottom of the prep screen cycles through six pages of keys, and
**f1** shows them all on one page from any screen (title, starter page, shop, decor,
report); the game waits until f1 or SPACE. In English, SPACE turns to a second page
that explains the Greek words in the game (ufadiko, marka, fakelaki, kagouras, ...).

**RETURN / ENTER** in the shop opens a menu of what can be done at that moment, with
each entry's key: only what makes sense now (sell and repair over a machine, hire or
fire, orders once there is a kantina, the wall only with the cursor in a locked room,
hide and fakelaki first while the police are coming). Arrows choose, RETURN / ENTER
(or SPACE, fire) does it, ESC closes; choosing an entry presses its key for the main
loop ([src/menu.asm](src/menu.asm)). The labels are rows of one string, and runs of
spaces in the text are stored as one byte (string ids are a byte, and bank &C4 is
nearly full).

The cursor is green on a free floor cell and red where you cannot build (walls, counter,
the cashier, and the walkway cells kept clear at the door and the token queue).

## Testing

```bash
make test
```

This boots the disk in the headless CPC 6128 emulator at `~/cpcemu` (override with
`CPCEMU=/path`) and types `RUN"UFADIKO`. It then plays a scripted session and checks the
game's memory at each step:

* the title page, and Load on a disc with no save yet (back to the title with a message);
* the starter page: three of the four 1982 cabinets installed and paid for;
* building: buy, buy, blocked cell, sell, switch to Greek;
* a month: customers come in, reach a machine and play; cash goes up; fast forward works;
  the report page appears with the correct bills;
* a machine that was set to break down does break and shows up in the report;
* the walls: rooms 2, 3 and 4 rented with X (cost, and blocked until the room next to it
  is open);
* February: the split screen comes back, the monthly counters reset, a full repair costs
  90.000, and the token price stays between 10 and 50;
* the basement: digging, froutakia, a video poker and a digital barbouti downstairs, a
  kantina with frappé, bougatsa, toast and juice upstairs, hiring all the staff including
  the second cashier, an exhaust fan from the decor page. With the shop open, the electrician fixes a worn
  machine, the kantina and the froutakia take money, and a raid is hidden with H.
  Then a month with a fakelaki, followed by a raid that gets through (fine and
  confiscation);
* twenty years: December 1985 rolls over into 1986. The `ERA86.BIN` pack is streamed into
  bank `&C5` next to the 1982 one, the price index goes to 21, a 1982 cabinet costs half
  and a 1986 release full price, and a 1985 pinball goes in. Then the game is saved with W, the written disc image is
  booted on a fresh machine, and Load restores the cash, date, machines and era packs;
* the catalogue: TAB (fire 2) steps through what is out in January 1986;
* pinballs: run from the title page, a 1982 pinball has faded half as far as a 1982 video
  game six years on;
* sound: the shop radio plays after New game and the PSG registers move with it, M
  switches it off (the chip goes quiet) and on again, and the police siren is on channel C
  during an alert;
* 2002, on a fresh machine: December 2001 rolls into January 2002 with money in euros and
  the euro news; June into July with the last-month news; after the July report comes the
  ending (its tune, a rating, the summing-up page), then the skyline reloaded from the
  disc, and SPACE goes back to the title page;
* timing: the Mode 0/Mode 1 split lands cleanly between lines 159 and 161, the idle loop
  runs at 50 fps, and so does the open shop with a few customers.

Screenshots go to `build/shots/`. With the shop full (8 customers) the game draws at
about 25 fps. The simulation counts frames, not loops, so game time runs at the same speed
either way.

`python3 tools/test_headless.py --split` runs only the split check. Use it if you change
anything in the interrupt handler.

### CPCEC: all five CRTC types

```bash
make cpcec
```

[tools/cpcectest.py](tools/cpcectest.py) boots the disc in [CPCEC](http://cngsoft.no-ip.org/cpcec.htm)
(at `~/tools/cpcec`, built with a small local patch that saves frames as BMP files and
presses keys from the command line; [tools/cpcecshot.sh](tools/cpcecshot.sh) drives it)
once for each CRTC type, 0 to 4. CPCEC emulates the CRTC, the gate array and the floppy
controller much more closely than the headless emulator. Each run checks the Revive8bit
screen while the game loads, the title picture, the first era pack streamed in through
AMSDOS, the starter page and the shop with its HUD; the shop frame must be identical, pixel
for pixel, on every CRTC type, so the Mode 0 / Mode 1 split lands on the same line on all
of them. The frames go to `build/cpcec/`.

To play it in an emulator:

```bash
make run-cpcec
```

```bash
make run-winape WINAPE=/mnt/c/path/to/WinAPE.exe
```

`make run-rvm` starts RetroVirtualMachine, but RVM 2 crashes on start-up under WSL here
(even with no disc), so CPCEC is the one that has been tried.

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
| `items` | 4 × 16×32 | kantina, froutaki, video poker, digital barbouti |
| `pinballs` | 10 × 16×32 | the ten pinballs: backglass with its own picture (the sun in shades, a bouzouki, the kiosk, a frappé, tomatoes, a football and a flare, a wedding cake, the coffee cup, ouzo, the millennium bug), score lamps, playfield with bumpers and flippers, coin door, legs |
| `cursor` | 2 × 16×16 | valid (green) and blocked (red) |
| `people` | 15 × 8×16 | cashier; 3 customer types and the electrician × (walk, walk, back view); guard; lookout |
| `sign` | 8×8 | "out of order" note for broken cabinets |
| `splash` | 160×160 | the title picture: Olympus across the gulf, the sun setting into the sea, the Rotunda's minaret, the White Tower with the flag, apartment blocks with lit windows and solar heaters, and a neon UFADIKO sign ([tools/make_skyline.lua](tools/make_skyline.lua)); stored as 160 screen lines (`SPLASH.BIN`) |

Mode 0 pixels are about 1.7× wider than they are tall, so the art is drawn squashed on
purpose.

## Text and languages

All text is in [src/strings.txt](src/strings.txt) as `ID | English | Greek`. Most of
it goes to bank `&C7` (`TEXT.BIN`). The strings after the `@C4` line (the one-line
descriptions of the 40 games and pinballs) are stored in the sprite bank `&C4`, behind the
sprites; the pointer table for all strings stays in `&C7`, and `get_str` pages in the
bank the string is in. The build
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
| `&0040-&3FFF` | low engine code and data (about 10K: interrupt, screen, drawing, rendering, disc access, music player, songs and effects), variables (about 2K), stack |
| `&4000-&7FFF` | bank window: `&C4` sprites, pinballs and the game descriptions · `&C5` the game cabinets (era packs) · `&C6` background copy (the title picture until the shop is drawn) · `&C7` firmware copy and text · or, with the plain map paged in, base RAM holding the font, the high engine code (game, simulation, customers, calendar, title, decor, ending; about 9K) and the pathfinding buffers |
| `&8000-&BFFF` | screen B |
| `&C000-&FFFF` | screen A |

The BASIC loader (written by [tools/make_loader.py](tools/make_loader.py)) first puts
the Revive8bit screen `REVIVE8B.SCR` up at `&C000` in Mode 0, in the sixteen inks from its
palette note (`assets/revive8b.txt`), like the other Revive8bit CPC games. Behind it, it
loads `GFX1.BIN` into bank `&C4`, `TEXT.BIN` (both languages, about 8.5K) into bank `&C7`
and `SPLASH.BIN` into bank `&C6`, then `ENGINE.BIN` at
`&4000`, holds the picture for ten seconds or until SPACE, and calls the engine. A small
stub copies the firmware's RAM away (see below), switches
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
code uses the middle of that range. The music player runs in the VSYNC interrupt instead
of this wait: its time per tick varies, and the split has to be exact. Because the
interrupt can land while any bank is paged in, the player, the songs and the effects
all live below `&4000`, and the handler saves every register the player touches.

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
docs/                    player's manuals, English and Greek (md + pdf), img/ screenshots
assets/                  Aseprite sources (.aseprite) and exports (.png); revive8b.scr/.txt
src/main.asm             boot stub, init, interrupt / raster split
src/hw.asm               hardware constants, RAMCFG macro
src/screen.asm           double buffer, addressing, blitters
src/keyboard.asm         matrix scan, key/joystick mapping, auto-repeat
src/math.asm             32-bit add/sub/halve, number formatting
src/text.asm             Mode 1 HUD text, language lookup
src/items.asm            what can be built (games, pinballs, kantina, gambling): release, price, popularity, wear
src/room.asm             both floors: maps, digging, objects, static-layer renderer
src/draw.asm             per-frame drawing: erase lists, cursor, customers, occlusion
src/disk.asm             firmware sandwich: era packs, the title picture, save and load
src/sound.asm            music control, sound effects, police siren, PSG access
src/playerakg.asm        Arkos Tracker 3 AKG player (unmodified)
src/path.asm             walkable map, BFS distance fields
src/custai.asm           customers and electrician: state machines, movement, money
src/decor.asm            decor page, smoke and air quality
src/help.asm             f1: the keys page, and the Greek words (in English)
src/menu.asm             RETURN / ENTER: the menu of what can be done now
src/sim.asm              open month: clock, arrivals, heat, raids, month report page
src/events.asm           calendar: inflation, eras, events, the euro, the law
src/title.asm            title page, loading pages, save/load
src/ending.asm           July 2002: the summing-up page, the rating, THE END
src/game.asm             main loop, prep input (buy/sell/repair/price/save), HUD
src/vars.asm             variables
src/strings.txt          English / Greek text
tools/make_loader.py     BASIC loader (Revive8bit screen, then the game)
tools/make_sprites.lua   pixel art (run by Aseprite)
tools/make_skyline.lua   the title picture (run by Aseprite)
tools/music.py           the tunes, compiled to Arkos AKG song data
tools/render_music.py    records the tunes from the emulator to WAV
tools/balance.py         twenty-year economy model
tools/build_assets.py    PNG/font/text -> CPC data
tools/font_data.py       5×7 font
tools/test_headless.py   automated boot + play test
tools/manual_shots.py    screenshots for the manuals (docs/img), both languages
tools/make_manuals.py    docs/manual_*.md -> PDF (headless Chrome / Edge)
tools/make_video.py      a ten-minute captioned video in English (make video)
tools/cpcectest.py       CPCEC test on all five CRTC types
tools/cpcecshot.sh       runs CPCEC headless: keys in, frames out
```
