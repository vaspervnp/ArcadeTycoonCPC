-- Arcade Tycoon: Ufadiko -- sprite/tile source art.
--
-- Run through Aseprite (the project uses the Aseprite MCP server):
--     aseprite -b --script tools/make_sprites.lua
-- or via MCP: run_lua_script { script = 'ASSETS="<repo>/assets" dofile("<repo>/tools/make_sprites.lua")' }
--
-- Every sprite is INDEXED with the 16-pen game palette below, so the palette
-- index of a pixel IS the CPC Mode 0 pen number. Index 16 is the
-- transparency key for masked sprites ('.' in the maps).
--
-- Map legend:  0-9 A-F = pen 0..15,  '.' = transparent (index 16).
-- Mode 0 pixels are ~1.7x wider than tall on a real monitor, so the art is
-- drawn "squashed": a 16x16 tile shows as a wide, flat floor tile.

local OUT = ASSETS or (app.params and app.params.assets) or "assets"

-- Pen -> RGB.  Must match tools/palette.py (PENS) and the INK table in src/.
local PAL = {
  {0,0,0},       -- 0  black            fw 0
  {0,0,128},     -- 1  blue             fw 1
  {0,0,255},     -- 2  bright blue      fw 2
  {128,0,0},     -- 3  red              fw 3
  {255,0,0},     -- 4  bright red       fw 6
  {255,128,0},   -- 5  orange           fw 15
  {255,255,0},   -- 6  bright yellow    fw 24
  {255,255,255}, -- 7  bright white     fw 26
  {128,128,128}, -- 8  grey ("white")   fw 13
  {128,0,128},   -- 9  magenta          fw 4
  {255,0,255},   -- 10 bright magenta   fw 8
  {0,255,255},   -- 11 bright cyan      fw 20
  {0,255,0},     -- 12 bright green     fw 18
  {255,128,128}, -- 13 pink             fw 16
  {0,128,128},   -- 14 cyan             fw 10
  {128,128,0},   -- 15 yellow (olive)   fw 12
}
local TRANS = 16

local function newSprite(w, h)
  local spr = Sprite(w, h, ColorMode.INDEXED)
  local pal = Palette(17)
  for i = 1, 16 do
    local c = PAL[i]
    pal:setColor(i - 1, Color{ r = c[1], g = c[2], b = c[3], a = 255 })
  end
  pal:setColor(TRANS, Color{ r = 0, g = 255, b = 128, a = 0 })
  spr:setPalette(pal)
  spr.transparentColor = TRANS
  local img = Image(w, h, ColorMode.INDEXED)
  img:clear(TRANS)
  return spr, img
end

local function idx(ch)
  if ch == "." then return TRANS end
  return tonumber(ch, 16)
end

-- paint rows of a char map at (ox, oy); subst maps placeholder letters -> char
local function paint(img, ox, oy, rows, subst)
  for y, row in ipairs(rows) do
    assert(#row == #rows[1], "ragged row " .. y .. ": " .. row)
    for x = 1, #row do
      local ch = row:sub(x, x)
      if subst and subst[ch] then ch = subst[ch] end
      img:putPixel(ox + x - 1, oy + y - 1, idx(ch))
    end
  end
end

local function finish(spr, img, name)
  spr:newCel(spr.layers[1], 1, img, Point(0, 0))
  spr:saveAs(OUT .. "/" .. name .. ".aseprite")
  spr:saveCopyAs(OUT .. "/" .. name .. ".png")
  print("wrote " .. name .. " " .. spr.width .. "x" .. spr.height)
  spr:close()
end

-------------------------------------------------------------------------------
-- TILES (16x16, opaque).  Order = tile id used in src/room.asm
-------------------------------------------------------------------------------
local BRICK_A = "3333333033333333"
local BRICK_B = "3330333333303333"
local MORTAR  = "0000000000000000"

local T = {}
T[#T+1] = { -- 0 FLOOR_A : blue arcade carpet
  "1111111111111111","1121111111119111","1111111111111111","1111111191111111",
  "1111111111111111","1191111111111121","1111111111111111","1111112111111111",
  "1111111111111111","1111111111191111","1121111111111111","1111111111111111",
  "1111119111111211","1111111111111111","1911111111111111","1111111111111111" }
T[#T+1] = { -- 1 FLOOR_B : magenta carpet
  "9999999999999999","9991999999999999","9999999999A99999","9999999999999999",
  "99999A9999999919","9999999999999999","9919999999999999","9999999991999999",
  "9999999999999999","999999A999999999","9999999999999A99","9919999999999999",
  "9999999999999999","99999999A9999999","9999999999999919","9999999999999999" }
local WALL_TOP = {
  MORTAR, "8888888888888888", MORTAR,
  BRICK_A, BRICK_A, BRICK_A, MORTAR,
  BRICK_B, BRICK_B, BRICK_B, MORTAR,
  BRICK_A, BRICK_A, BRICK_A, MORTAR,
  BRICK_B }
T[#T+1] = WALL_TOP -- 2 WALL_TOP
local function neon(glow, tube)
  local t = {}
  for i, r in ipairs(WALL_TOP) do t[i] = r end
  t[7]  = ("33gggggggggggg33"):gsub("g", glow)
  t[8]  = ("3gttttttttttttg3"):gsub("[gt]", { g = glow, t = tube })
  t[9]  = ("gt777777777777tg"):gsub("[gt]", { g = glow, t = tube })
  t[10] = ("3gttttttttttttg3"):gsub("[gt]", { g = glow, t = tube })
  t[11] = ("33gggggggggggg33"):gsub("g", glow)
  return t
end
T[#T+1] = neon("9", "A") -- 3 WALL_NEON_PINK
T[#T+1] = neon("E", "B") -- 4 WALL_NEON_CYAN
T[#T+1] = { -- 5 WALL_POSTER (space shooter poster)
  MORTAR, "8888888888888888", MORTAR,
  "3337777777777333", "3337111111117333", "3337116111117333", "0007111116117000",
  "3337111111117333", "3337116661117333", "3337166666117333", "0007111111117000",
  "3337444444447333", "3337477474747333", "3337777777777333", MORTAR,
  BRICK_B }
T[#T+1] = { -- 6 WALL_LOW (brick + wooden skirting)
  BRICK_B, BRICK_B, MORTAR,
  BRICK_A, BRICK_A, BRICK_A, MORTAR,
  BRICK_B, BRICK_B, BRICK_B, MORTAR,
  "FFFFFFFFFFFFFFFF", "5555555555555555", "FFFFFFFFFFFFFFFF", "FFFFFFFFFFFFFFFF",
  MORTAR }
local SIDE_L, SIDE_R = {}, {}
for i = 1, 16 do
  SIDE_L[i] = "0000000000088780"
  SIDE_R[i] = "0878800000000000"
end
T[#T+1] = SIDE_L -- 7 SIDE_L
T[#T+1] = SIDE_R -- 8 SIDE_R
T[#T+1] = { -- 9 FRONT (low front wall: cap + brick face)
  "7777777777777777", "8888888888888888", "8888888888888888", MORTAR,
  BRICK_A, BRICK_A, MORTAR, BRICK_B, BRICK_B, MORTAR,
  BRICK_A, BRICK_A, MORTAR, BRICK_B, BRICK_B, MORTAR }
T[#T+1] = { -- 10 DOOR (doormat + street pavement)
  "0FFFFFFFFFFFFFF0", "0F5F5F5F5F5F5FF0", "0FF5F5F5F5F5F5F0", "0F5F5F5F5F5F5FF0",
  "0FFFFFFFFFFFFFF0", "8888888888888888", "7777777777777777", "8888888888888888",
  "8880888888808888", "8888888888888888", "0000000000000000", "8888888088888880",
  "8888888088888880", "8888888888888888", "0000000000000000", "8880888888808888" }
T[#T+1] = { -- 11 COUNTER_L (cash register on top)
  "0000000000000000", "0777777777777777", "0755588888855555", "0755586666855555",
  "0755588888855555", "0755588888855555", "0777777777777777", "0FFFFFFFFFFFFFFF",
  "0F5FFFFFFFFFFFFF", "0F5FFFFFFFFFFFFF", "0F5FFFFFFFFFFFFF", "0F5FFFFFFFFFFFFF",
  "0F5FFFFFFFFFFFFF", "0F55555555555555", "0FFFFFFFFFFFFFFF", "0000000000000000" }
T[#T+1] = { -- 12 COUNTER_R (brass tokens / markes)
  "0000000000000000", "7777777777777770", "5555555555555570", "5556565555555570",
  "5555655555555570", "5555555555555570", "7777777777777770", "FFFFFFFFFFFFFFF0",
  "FFFFFFFFFFFFF5F0", "FFFFFFFFFFFFF5F0", "FFFFFFFFFFFFF5F0", "FFFFFFFFFFFFF5F0",
  "FFFFFFFFFFFFF5F0", "55555555555555F0", "FFFFFFFFFFFFFFF0", "0000000000000000" }
T[#T+1] = { -- 13 STAIRS_DOWN (ground floor, appears with the basement)
  "7777777777777777", "8888888888888888", "0000000000000000", "0888888888888880",
  "0000000000000000", "00FFFFFFFFFFFF00", "0000000000000000", "000FFFFFFFFFF000",
  "0000000000000000", "0003333333333000", "0000000000000000", "0000333333330000",
  "0000000000000000", "0000000000000000", "0000000000000000", "0000000000000000" }
local CURTAIN = {}
for i = 1, 16 do
  CURTAIN[i] = (i % 2 == 0) and "4334433443344334" or "3443344334433443"
end
CURTAIN[16] = "0000000000000000"
T[#T+1] = CURTAIN -- 14 CURTAIN (hides the basement stairs)
local STONE_A = "8888888088888888"
local STONE_B = "8880888888808888"
local BWALL = {
  MORTAR, STONE_A, STONE_A, STONE_A, MORTAR, STONE_B, STONE_B, STONE_B,
  MORTAR, STONE_A, STONE_A, STONE_A, MORTAR, STONE_B, STONE_B, STONE_B }
T[#T+1] = BWALL -- 15 BWALL (basement, upper wall)
local BWALL_LOW = {}
for i, r in ipairs(BWALL) do BWALL_LOW[i] = r end
BWALL_LOW[6] = "8880888668808888" -- a bare bulb
BWALL_LOW[7] = "8880888668808888"
BWALL_LOW[13] = "1111111111111111"
BWALL_LOW[14] = "1111111111111111"
BWALL_LOW[15] = "0000000000000000"
BWALL_LOW[16] = "0000000000000000"
T[#T+1] = BWALL_LOW -- 16 BWALL_LOW
T[#T+1] = { -- 17 BFLOOR_A (dark red)
  "3333333333333333", "3303333333333333", "3333333333303333", "3333333333333333",
  "3333330333333333", "3333333333333303", "3333333333333333", "3033333333333333",
  "3333333330333333", "3333333333333333", "3333333333333033", "3330333333333333",
  "3333333333333333", "3333333033333333", "3333333333333333", "3333333333303333" }
T[#T+1] = { -- 18 BFLOOR_B (black)
  "0000000000000000", "0000000000030000", "0300000000000000", "0000000000000000",
  "0000000300000000", "0000000000000030", "0000000000000000", "0000300000000000",
  "0000000000000000", "0000000000300000", "0030000000000000", "0000000000000000",
  "0000000000000300", "0000003000000000", "0000000000000000", "3000000000000000" }
T[#T+1] = { -- 19 BFRONT (basement front wall)
  "7777777777777777", "8888888888888888", "8888888888888888", MORTAR,
  STONE_A, STONE_A, MORTAR, STONE_B, STONE_B, MORTAR,
  STONE_A, STONE_A, MORTAR, STONE_B, STONE_B, MORTAR }
T[#T+1] = { -- 20 STAIRS_UP (basement)
  "0000333333330000", "0000000000000000", "000FFFFFFFFFF000", "0000000000000000",
  "00FFFFFFFFFFFF00", "0000000000000000", "0888888888888880", "0000000000000000",
  "8888888888888888", "0000000000000000", "8888888888888888", "7777777777777777",
  "3333333333333333", "3303333333333333", "3333333333303333", "3333333333333333" }

do
  local spr, img = newSprite(16 * #T, 16)
  for i, t in ipairs(T) do
    assert(#t == 16, "tile " .. (i - 1) .. " has " .. #t .. " rows")
    paint(img, (i - 1) * 16, 0, t)
  end
  finish(spr, img, "tiles")
end

-------------------------------------------------------------------------------
-- CABINETS (16x32, masked). Footprint = bottom tile, top half overlaps the
-- tile above. Placeholders: b body, d trim, m marquee, x marquee text,
-- screen rows come from each game's 6x7 screen art.
-------------------------------------------------------------------------------
local CAB = {
  "................",
  "................",
  "...0000000000...",
  "..0mmmmmmmmmm0..",
  "..0mxmxxmxmxm0..",
  "..0mmmmmmmmmm0..",
  "..0dddddddddd0..",
  "..0b00000000b0..",
  "..0b0SSSSSS0b0..", -- 8..14 screen
  "..0b0SSSSSS0b0..",
  "..0b0SSSSSS0b0..",
  "..0b0SSSSSS0b0..",
  "..0b0SSSSSS0b0..",
  "..0b0SSSSSS0b0..",
  "..0b0SSSSSS0b0..",
  "..0b00000000b0..",
  "..0bbbbbbbbbb0..",
  ".0dddddddddddd0.",
  ".0dd0ddd4d6ddd0.",
  ".0dddddddddddd0.",
  "..0bbbbbbbbbb0..",
  "..0bbbb88bbbb0..",
  "..0bbb8668bbb0..",
  "..0bbbb88bbbb0..",
  "..0bbbbbbbbbb0..",
  "..0bbbbbbbbbb0..",
  "..0bbbbbbbbbb0..",
  "..0dddddddddd0..",
  "..000000000000..",
  "................",
  "................",
  "................",
}
local GAMES = {
  { -- 0 Uzay Marauders : blue cab, green marquee, invaders on screen
    s = { b = "1", d = "2", m = "C", x = "0" },
    screen = { "0C0C0C", "000000", "C0C0C0", "000000", "000000", "000000", "00B000" } },
  { -- 1 Puck-Makis : yellow candy cab, maze + puck
    s = { b = "6", d = "5", m = "2", x = "6" },
    screen = { "222222", "207072", "200602", "206602", "207072", "222222", "000000" } },
  { -- 2 Gaidaros Kong : red cab, girders and ladders
    s = { b = "4", d = "3", m = "5", x = "7" },
    screen = { "050000", "444440", "00000B", "044444", "0B0000", "444444", "006000" } },
  { -- 3 Galaxias '82 : grey cab, starfield formation
    s = { b = "8", d = "7", m = "1", x = "6" },
    screen = { "6A6A6A", "0A0A0A", "700070", "000700", "070000", "000000", "004000" } },
}
GAMES[#GAMES+1] = { -- 6 Video poker (basement): magenta casino cab, cards
  s = { b = "9", d = "A", m = "4", x = "6" },
  screen = { "000000", "770770", "740740", "770770", "700700", "000000", "0C0C0C" } }

local KANTINA = { -- 4 snack bar: fridge with frappes, counter with bougatsa
  "................",
  "................",
  "..000000000000..",
  "..077777777770..",
  "..074474744770..",
  "..077777777770..",
  "..000000000000..",
  "..0EEEEEEEEEE0..",
  "..0E7B7B7B7BE0..",
  "..0EEEEEEEEEE0..",
  "..0E5D5D5D5DE0..",
  "..0EEEEEEEEEE0..",
  "..0E6B6B6B6BE0..",
  "..0EEEEEEEEEE0..",
  "..0E7B7B7B7BE0..",
  "..0EEEEEEEEEE0..",
  ".00000000000000.",
  ".05555555555550.",
  ".05F7F7F55666F0.",
  ".05555555555550.",
  ".0FFFFFFFFFFFF0.",
  ".0F5FFFFFFFF5F0.",
  ".0F5FFFFFFFF5F0.",
  ".0F5FFFFFFFF5F0.",
  ".0F5FFFFFFFF5F0.",
  ".0FFFFFFFFFFFF0.",
  ".00000000000000.",
  "................",
  "................",
  "................",
  "................",
  "................",
}
local FROUTAKI = { -- 5 fruit machine (basement): reels, payout tray, lever
  "................",
  "................",
  "...0000000000...",
  "..066666666660.4",
  "..064646464660.8",
  "..066666666660.8",
  "..099999999990.8",
  "..097707707790.8",
  "..094406604490.8",
  "..094406604490.8",
  "..097707707790.8",
  "..099999999990.8",
  "..088888888880.8",
  "..080006600080..",
  "..088888888880..",
  "..099999999990..",
  "..099999999990..",
  "..09AAAAAAAA90..",
  "..096677776690..",
  "..09AAAAAAAA90..",
  "..099999999990..",
  "..099999999990..",
  "..099999999990..",
  "..099999999990..",
  "..099999999990..",
  "..099999999990..",
  "..099999999990..",
  "..000000000000..",
  "................",
  "................",
  "................",
  "................",
}
-- sheet order = item ids: 0-3 arcade, 4 kantina, 5 froutaki, 6 video poker
do
  local spr, img = newSprite(16 * 7, 32)
  local function cab(i, game)
    local rows = {}
    for y, r in ipairs(CAB) do
      if y >= 9 and y <= 15 then
        r = r:gsub("SSSSSS", game.screen[y - 8])
      end
      rows[y] = r
    end
    paint(img, i * 16, 0, rows, game.s)
  end
  for g = 1, 4 do cab(g - 1, GAMES[g]) end
  assert(#KANTINA == 32 and #FROUTAKI == 32)
  paint(img, 4 * 16, 0, KANTINA)
  paint(img, 5 * 16, 0, FROUTAKI)
  cab(6, GAMES[5])
  finish(spr, img, "cabinets")
end

-------------------------------------------------------------------------------
-- CURSOR (16x16, masked): frame 0 = valid (green), frame 1 = blocked (red)
-------------------------------------------------------------------------------
local CURSOR = {
  "ccccc......ccccc",
  "cc............cc",
  "c..............c",
  "c..............c",
  "................",
  "................",
  "................",
  "................",
  "................",
  "................",
  "................",
  "................",
  "c..............c",
  "c..............c",
  "cc............cc",
  "ccccc......ccccc",
}
do
  local spr, img = newSprite(32, 16)
  paint(img, 0, 0, CURSOR, { c = "C" })
  paint(img, 16, 0, CURSOR, { c = "4" })
  finish(spr, img, "cursor")
end

-------------------------------------------------------------------------------
-- PEOPLE (8x16, masked)
--   0      cashier (cyan uniform)
--   1..3   customer type A (red top):   walk 1, walk 2, back view (playing)
--   4..6   customer type B (green top)
--   7..9   customer type C (yellow top, kid with a cap)
-- h hair, s skin, t top, W top detail, p trousers
-------------------------------------------------------------------------------
local HEAD_FRONT = {
  "..0hh0..",
  ".0hhhh0.",
  ".0ssss0.",
  ".00ss00.",
  ".0ssss0.",
  "..0ss0..",
}
local HEAD_BACK = {
  "..0hh0..",
  ".0hhhh0.",
  ".0hhhh0.",
  ".0hhhh0.",
  ".0hhhh0.",
  "..0ss0..",
}
local BODY_FRONT = {
  ".0tWWt0.",
  "0ttWWtt0",
  "0ttWWtt0",
  "0sttttS0",
  ".0tttt0.",
}
local BODY_BACK = {           -- arms forward on the controls
  ".0tttt0.",
  "0tttttt0",
  "0tttttt0",
  ".0tttt0.",
  ".0tttt0.",
}
local LEGS_STAND = {
  ".0pppp0.",
  ".0pppp0.",
  ".0p00p0.",
  ".0p00p0.",
  ".00..00.",
}
local LEGS_STRIDE = {
  ".0pppp0.",
  ".0p00p0.",
  "0p0..0p0",
  "0p0..0p0",
  "00....00",
}
local function person(head, body, legs)
  local t = {}
  for _, part in ipairs({ head, body, legs }) do
    for _, r in ipairs(part) do t[#t + 1] = r end
  end
  return t
end
local FRONT1 = person(HEAD_FRONT, BODY_FRONT, LEGS_STAND)
local FRONT2 = person(HEAD_FRONT, BODY_FRONT, LEGS_STRIDE)
local BACK   = person(HEAD_BACK, BODY_BACK, LEGS_STAND)
local CASHIER = { h = "F", s = "D", S = "D", t = "B", W = "7", p = "1" }
local TYPES = {
  { h = "0", s = "D", S = "D", t = "4", W = "6", p = "2" },  -- A: red top, jeans
  { h = "5", s = "D", S = "D", t = "C", W = "7", p = "F" },  -- B: green top, ginger
  { h = "2", s = "D", S = "D", t = "6", W = "4", p = "1" },  -- C: kid, blue cap
}
-- staff: 10-12 electrician (walk, walk, back view while fixing),
--        13 guard (dark suit, shades), 14 lookout (grey jacket, cigarette)
TYPES[#TYPES + 1] = { h = "5", s = "D", S = "D", t = "5", W = "6", p = "F" }
local GUARD = { h = "0", s = "D", S = "D", t = "1", W = "7", p = "1" }
local LOOKOUT = { h = "F", s = "D", S = "7", t = "8", W = "0", p = "1" }
local SHADES = person({ "..0hh0..", ".0hhhh0.", ".0ssss0.", ".000000.", ".0ssss0.", "..0ss0.." },
                      BODY_FRONT, LEGS_STAND)
do
  local spr, img = newSprite(8 * 15, 16)
  paint(img, 0, 0, FRONT1, CASHIER)
  for i, colours in ipairs(TYPES) do
    local x = 8 + (i - 1) * 24
    paint(img, x, 0, FRONT1, colours)
    paint(img, x + 8, 0, FRONT2, colours)
    paint(img, x + 16, 0, BACK, colours)
  end
  paint(img, 13 * 8, 0, SHADES, GUARD)
  paint(img, 14 * 8, 0, FRONT1, LOOKOUT)
  finish(spr, img, "people")
end

-------------------------------------------------------------------------------
-- SIGN (8x8, masked): "out of order" note stuck on a broken cabinet's screen
-------------------------------------------------------------------------------
do
  local spr, img = newSprite(8, 8)
  paint(img, 0, 0, {
    "47777774",
    "74777747",
    "77477477",
    "77744777",
    "77477477",
    "74777747",
    "47777774",
    "........",
  })
  finish(spr, img, "sign")
end
