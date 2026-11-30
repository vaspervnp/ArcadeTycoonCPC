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
-- Cabinet styles. Placeholders: b body, d trim, m marquee, x marquee text;
-- "SSSSSS" rows take the game's 6x7 screen art, top to bottom.
local SITDOWN = { -- racing: screen, steering wheel, seat
  "................", "................",
  "..000000000000..", "..0mmmmmmmmmm0..", "..0mxmxxmxmxm0..", "..0mmmmmmmmmm0..",
  "..0dddddddddd0..", ".0bb00000000bb0.",
  ".0bb0SSSSSS0bb0.", ".0bb0SSSSSS0bb0.", ".0bb0SSSSSS0bb0.", ".0bb0SSSSSS0bb0.",
  ".0bb0SSSSSS0bb0.", ".0bb0SSSSSS0bb0.", ".0bb0SSSSSS0bb0.",
  ".0bb00000000bb0.", ".0bbbbbbbbbbbb0.", ".0bbb000000bbb0.", ".0bb00b88b00bb0.",
  ".0bbb000000bbb0.", ".0bbbbbbbbbbbb0.", ".00000000000000.",
  "..0dddddddddd0..", "..0d00000000d0..", "..0d0dddddd0d0..", "..0d0dddddd0d0..",
  "..0dddddddddd0..", "..000000000000..",
  "................", "................", "................", "................",
}
local LIGHTGUN = {} -- upright with a gun on each side of the panel
for i, r in ipairs(CAB) do LIGHTGUN[i] = r end
LIGHTGUN[19] = ".44dddddddddd22."
local DANCE = { -- screen over a big step platform
  "................", "................",
  "...0000000000...", "..0mmmmmmmmmm0..", "..0mxmxxmxmxm0..", "..0mmmmmmmmmm0..",
  "..0bbbbbbbbbb0..", "..0b00000000b0..",
  "..0b0SSSSSS0b0..", "..0b0SSSSSS0b0..", "..0b0SSSSSS0b0..", "..0b0SSSSSS0b0..",
  "..0b0SSSSSS0b0..", "..0b0SSSSSS0b0..", "..0b0SSSSSS0b0..",
  "..0b00000000b0..", "..0bbbbbbbbbb0..",
  "0000000000000000", "0dddddddddddddd0", "0dd44dd66dd22dd0", "0dd44dd66dd22dd0",
  "0dddddddddddddd0", "0dd66dd22dd44dd0", "0dd66dd22dd44dd0", "0dddddddddddddd0",
  "0000000000000000",
  "................", "................", "................", "................",
  "................", "................",
}
local PCDESK = { -- LAN cafe: CRT on a desk, keyboard, chair
  "................", "................", "................",
  "...0000000000...", "..088888888880..", "..080000000080..",
  "..080SSSSSS080..", "..080SSSSSS080..", "..080SSSSSS080..", "..080SSSSSS080..",
  "..080SSSSSS080..", "..080SSSSSS080..", "..080SSSSSS080..",
  "..080000000080..", "..088888888880..", "....00888800....",
  "0000000000000000", "0FFFFFFFFFFFFFF0", "0F888888888FFFF0", "0F777777777F44F0",
  "0FFFFFFFFFFFFFF0", "00F0000000000F00", ".0F0........0F0.", ".0F0..0110..0F0.",
  ".0F0.011110.0F0.", ".0F0.011110.0F0.", ".000..0110..000.",
  "................", "................", "................", "................",
  "................",
}

-- The 30 games, in id order; 6 per era (era packs ERA82..ERA00 on the disc).
local GAMES = {
  -- era 0: 1982-85
  { CAB, { b = "1", d = "2", m = "C", x = "0" }, -- Uzay Marauders
    { "0C0C0C", "000000", "C0C0C0", "000000", "000000", "000000", "00B000" } },
  { CAB, { b = "6", d = "5", m = "2", x = "6" }, -- Puck-Makis
    { "222222", "207072", "200602", "206602", "207072", "222222", "000000" } },
  { CAB, { b = "4", d = "3", m = "5", x = "7" }, -- Gaidaros Kong
    { "050000", "444440", "00000B", "044444", "0B0000", "444444", "006000" } },
  { CAB, { b = "8", d = "7", m = "1", x = "6" }, -- Galaxias '82
    { "6A6A6A", "0A0A0A", "700070", "000700", "070000", "000000", "004000" } },
  { CAB, { b = "C", d = "E", m = "6", x = "0" }, -- Vatrahos Egnatias
    { "222222", "255222", "222255", "000000", "404004", "000000", "00C000" } },
  { CAB, { b = "9", d = "A", m = "C", x = "0" }, -- Saranta-Podarousa
    { "0A00A0", "CCCCC0", "000A00", "A00000", "00000A", "000000", "006000" } },
  -- era 1: 1986-89
  { CAB, { b = "5", d = "F", m = "4", x = "6" }, -- Souvlaki Fighter
    { "000000", "4000B0", "4400BB", "4000B0", "404B0B", "000000", "555555" } },
  { SITDOWN, { b = "4", d = "7", m = "2", x = "6" }, -- Egnatia Drift
    { "222222", "2C22C2", "088880", "888888", "884488", "844448", "888888" } },
  { CAB, { b = "2", d = "1", m = "5", x = "7" }, -- Diplo Dribble
    { "444000", "050000", "000000", "005000", "0B0040", "000000", "555555" } },
  { CAB, { b = "B", d = "E", m = "A", x = "7" }, -- Bougatsa Bobble
    { "0B0000", "B0B0C0", "0B0CCC", "000000", "0B0000", "B0B060", "555555" } },
  { CAB, { b = "1", d = "2", m = "4", x = "6" }, -- Diplo Drakoumel
    { "000000", "0D00D0", "2B004B", "2B004B", "020040", "000000", "FFFFFF" } },
  { CAB, { b = "E", d = "B", m = "4", x = "6" }, -- Tetrakis
    { "000000", "004000", "004400", "000020", "220220", "6CC662", "66CC66" } },
  -- era 2: 1990-94
  { CAB, { b = "8", d = "7", m = "4", x = "6" }, -- Final Fasaria
    { "999999", "000000", "0D00D0", "0B00E0", "0B00E0", "000000", "888888" } },
  { CAB, { b = "2", d = "1", m = "6", x = "4" }, -- Omonoia Brawler II
    { "222222", "000000", "4000B0", "44006B", "4000B0", "000000", "FFFFFF" } },
  { CAB, { b = "3", d = "4", m = "6", x = "0" }, -- Mortal Kombos
    { "000000", "600060", "C0004C", "60006C", "600060", "000000", "333333" } },
  { CAB, { b = "4", d = "3", m = "2", x = "7" }, -- Galis Jam '93
    { "000000", "057000", "007700", "000000", "2B0040", "000000", "555555" } },
  { SITDOWN, { b = "2", d = "1", m = "4", x = "7" }, -- Dafni USA
    { "222222", "666666", "088880", "888888", "8448B8", "844BB8", "888888" } },
  { CAB, { b = "4", d = "3", m = "7", x = "4" }, -- Samouraki Showdown
    { "0000F0", "000F00", "0D0F00", "0B7B00", "0B0B00", "000000", "FFFFFF" } },
  -- era 3: 1995-99
  { CAB, { b = "1", d = "2", m = "4", x = "7" }, -- Tekes 3
    { "999999", "000000", "0D00D0", "4B0021", "4B0021", "000000", "AAAAAA" } },
  { CAB, { b = "4", d = "3", m = "7", x = "2" }, -- Metalliko Saligkari
    { "222222", "000000", "0F8800", "088880", "880088", "000000", "FFFFFF" } },
  { LIGHTGUN, { b = "4", d = "3", m = "6", x = "0" }, -- Time Krisi
    { "000000", "004000", "044400", "004000", "000000", "0000B0", "888888" } },
  { LIGHTGUN, { b = "9", d = "A", m = "C", x = "0" }, -- Spiti ton Pethamenon
    { "000000", "0C00C0", "CCC0C0", "0C00C0", "000000", "004000", "333333" } },
  { DANCE, { b = "B", d = "E", m = "A", x = "7" }, -- Zeibekiko Revolution
    { "000000", "040600", "444666", "040600", "000000", "020B00", "000000" } },
  { SITDOWN, { b = "6", d = "5", m = "C", x = "0" }, -- Trelo Taxi
    { "222222", "666666", "066660", "088880", "888888", "800008", "888888" } },
  -- era 4: 2000-02
  { PCDESK, {}, -- Kafeneio Strike
    { "222222", "8888F8", "800008", "000000", "000000", "007700", "088770" } },
  { CAB, { b = "9", d = "A", m = "6", x = "0" }, -- Tekes Tag
    { "999999", "000000", "D00D0D", "B00B04", "B00B04", "000000", "AAAAAA" } },
  { CAB, { b = "5", d = "F", m = "C", x = "7" }, -- Virtua Tavli
    { "FFFFFF", "F7F4F7", "FF7F4F", "555555", "F4F7F4", "FF4F7F", "FFFFFF" } },
  { DANCE, { b = "A", d = "9", m = "6", x = "4" }, -- Pump It Papou
    { "000000", "404040", "040404", "404040", "000000", "0B0B00", "000000" } },
  { SITDOWN, { b = "7", d = "8", m = "4", x = "7" }, -- Initial Dimitris
    { "000000", "222222", "0E77E0", "888888", "877778", "888888", "00C800" } },
  { PCDESK, {}, -- Pro Evolution Frappe
    { "CCCCCC", "C7CCCC", "CC7C4C", "C7777C", "CC4C7C", "CCCC7C", "CCCCCC" } },
}
local POKER = { CAB, { b = "9", d = "A", m = "4", x = "6" }, -- video poker (basement)
  { "000000", "770770", "740740", "770770", "700700", "000000", "0C0C0C" } }

-- a cabinet: template with its screen rows substituted in order
local function cabinet(img, x, game)
  local rows, n = {}, 0
  for y, r in ipairs(game[1]) do
    if r:find("SSSSSS") then
      n = n + 1
      r = r:gsub("SSSSSS", game[3][n])
    end
    rows[y] = r
  end
  assert(#rows == 32 and n == 7, "template must be 32 rows with 7 screen rows")
  paint(img, x, 0, rows, game[2])
end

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
local BARBOUTI = { -- digital barbouti (basement): LED board, two dice on the felt
  "................",
  "................",
  "...0000000000...",
  "...0333333330...",
  "...0343434340...",
  "...0333333330...",
  "...0000000000...",
  ".00000000000000.",
  ".0CCCCCCCCCCCC0.",
  ".0CC777CC077CC0.",
  ".0CC707CC777CC0.",
  ".0CC777CC770CC0.",
  ".0CCCCCCCCCCCC0.",
  ".0CCCC6666CCCC0.",
  ".0CCCCCCCCCCCC0.",
  ".00000000000000.",
  "..088888888880..",
  "..080066660080..",
  "..088888888880..",
  "..099999999990..",
  "..09A4A4A4A490..",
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
}
-- games sheet: 30 x 16x32, split into era packs by build_assets.py
do
  local spr, img = newSprite(16 * #GAMES, 32)
  for g, game in ipairs(GAMES) do cabinet(img, (g - 1) * 16, game) end
  finish(spr, img, "games")
end
-- items sheet (always in memory): kantina, froutaki, video poker, barbouti
do
  local spr, img = newSprite(16 * 4, 32)
  assert(#KANTINA == 32 and #FROUTAKI == 32 and #BARBOUTI == 32)
  paint(img, 0, 0, KANTINA)
  paint(img, 16, 0, FROUTAKI)
  cabinet(img, 32, POKER)
  paint(img, 48, 0, BARBOUTI)
  finish(spr, img, "items")
end

-------------------------------------------------------------------------------
-- PINBALLS (16x32 each, masked): ten flippers (fliperakia), released across
-- the five eras like the video games. Front view: the backglass with its own
-- picture (12x9), the score lamps, the playfield in perspective with bumpers,
-- slingshots, the ball and the flippers, the lockdown bar, the cabinet with
-- its coin door, and the legs.
-- Placeholders: R frame/backbox, b backglass ground, P playfield, U bumpers,
-- K cabinet; the art uses real pens (0-F) and b.
-------------------------------------------------------------------------------
local PIN_BODY = {
  "..RRRRRRRRRRRR..",
  -- rows 1-9: ".R" .. art .. "R."
  ".RRRRRRRRRRRRRR.",
  ".R060606060606R.",
  ".88PPPPPPPPPP88.",
  ".8PPUPPPPPUPPP8.",
  ".8PUUUPPPUUUPP8.",
  ".8PPUPPUPPUPPP8.",
  ".8PPPPUUUPPPPP8.",
  ".8PPPPPUPPPPPP8.",
  ".8PPPPPP7PPPPP8.",
  ".8P7PPPPPPPP7P8.",
  ".8PP77PPPP77PP8.",
  ".8PPPP7PP7PPPP8.",
  ".8PPPPP00PPPPP8.",
  ".88888888888888.",
  ".KKKKKKKKKKKKKK.",
  ".KKKKK0440KKKKK.",
  ".KKKKK0000KKKKK.",
  ".KKKKK0660KKKKK.",
  ".KKKKKKKKKKKKKK.",
  "..88........88..",
  "..88........88..",
  ".888.......888..",
}

local PINBALLS = {
  { -- KAMAKI, 1982: the sun in shades over the sea
    c = { R = "5", b = "2", P = "1", U = "6", K = "5" },
    art = { "bbbb6666bbbb", "bb66666666bb", "b6666666666b", "b0000660000b", "b6000660006b",
            "b6666666666b", "bb66644666bb", "bbb666666bbb", "EEEEEEEEEEEE" } },
  { -- BOUZOUKI NIGHTS, 1983: a bouzouki and the plates
    c = { R = "9", b = "0", P = "9", U = "6", K = "3" },
    art = { "bbbbbbbbbb58", "bbbbbbbbb5bb", "bbbbbbbb5bbb", "bbbbbbb5bbbb", "bb5555Fbbbbb",
            "b555555bb77b", "b550555b7b7b", "b555555bb77b", "bb5555bbbbbb" } },
  { -- PERIPTERO, 1985: the kiosk with its awning and magazines
    c = { R = "4", b = "E", P = "E", U = "4", K = "4" },
    art = { "b4747474747b", "b4747474747b", "bb88888888bb", "bb86D6C6A8bb", "bb85B5D568bb",
            "bb88888888bb", "bb80000008bb", "bb88888888bb", "bbb8bbbb8bbb" } },
  { -- FRAPPE FRENZY, 1987: the glass, the foam, the straw
    c = { R = "A", b = "9", P = "5", U = "7", K = "9" },
    art = { "bbbbbb4bbbbb", "bbbbbb4bbbbb", "bb77777777bb", "bb77777777bb", "bb85555558bb",
            "bb85555558bb", "bbb855558bbb", "bbb855558bbb", "bbbb8888bbbb" } },
  { -- LAIKI AGORA, 1988: tomatoes on the crate
    c = { R = "C", b = "6", P = "C", U = "4", K = "F" },
    art = { "bbbCbbbbbCbb", "bb444bbb444b", "b44744bb4474", "b44444bb4444", "bb444bbbb444",
            "bFFFFFFFFFFb", "bF5F5F5F5FFb", "bFFFFFFFFFFb", "bbbbbbbbbbbb" } },
  { -- DERBY NIGHT, 1990: the ball and a red flare, under the lights
    c = { R = "3", b = "0", P = "C", U = "7", K = "1" },
    art = { "bbbbbbbb4bbb", "bbbbbbb444bb", "bbbbbbbb5bbb", "bb7777bb8bbb", "b770077b8bbb",
            "b707707b8bbb", "b770077bbbbb", "bb7777bbbbbb", "CCCCCCCCCCCC" } },
  { -- KOUMBAROS FAMILY, 1992: the wedding cake
    c = { R = "7", b = "D", P = "D", U = "A", K = "8" },
    art = { "bbbbb43bbbbb", "bbbb7777bbbb", "bbbb7D77bbbb", "bbb777777bbb", "bbb7D77D7bbb",
            "bb77777777bb", "bb7D77D77Dbb", "b8888888888b", "bbbbbbbbbbbb" } },
  { -- KAFETZOU, 1994: the eye in the coffee cup
    c = { R = "6", b = "9", P = "1", U = "B", K = "9" },
    art = { "b6bbbbbbbb6b", "bb77777777bb", "bb70BBBB0777", "bb7B0220B7b7", "bb70BBBB0777",
            "bbb777777bbb", "bbbb7777bbbb", "bb88888888bb", "bbbbbbbbbbbb" } },
  { -- OUZO OVERDRIVE, 1997: the bottle and a cloudy glass
    c = { R = "B", b = "2", P = "2", U = "7", K = "E" },
    art = { "bbb88bbbbbbb", "bbb88bbbbbbb", "bb8778bbbbbb", "bb7777bbbbbb", "bb7EE7bb88bb",
            "bb7EE7b8778b", "bb7777b8778b", "bb7777b8888b", "bb8888bbbbbb" } },
  { -- MILLENNIUM BUG, 1999: the bug that would end the world
    c = { R = "C", b = "0", P = "0", U = "C", K = "0" },
    art = { "bCbbbbbbbbCb", "bbCbbbbbbCbb", "bbbCCCCCCbbb", "bbCC7CC7CCbb", "bCCCCCCCCCCb",
            "CbCC0CC0CCbC", "bbCCCCCCCCbb", "bCbCCCCCCbCb", "bbbbb44bbbbb" } },
}

do
  local spr, img = newSprite(16 * #PINBALLS, 32)
  for i, pin in ipairs(PINBALLS) do
    local rows = { PIN_BODY[1] }
    for _, a in ipairs(pin.art) do
      assert(#a == 12, "pinball " .. i .. " art row: " .. a)
      rows[#rows + 1] = ".R" .. a .. "R."
    end
    for r = 2, #PIN_BODY do rows[#rows + 1] = PIN_BODY[r] end
    assert(#rows == 32, "pinball " .. i .. " has " .. #rows .. " rows")
    paint(img, (i - 1) * 16, 0, rows, pin.c)
  end
  finish(spr, img, "pinballs")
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
