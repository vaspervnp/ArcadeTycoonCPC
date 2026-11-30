-- Arcade Tycoon: Ufadiko -- the title picture: Thessaloniki's waterfront at dusk.
--
-- Run through the Aseprite MCP server (run_lua_script):
--     ASSETS="<repo>/assets" dofile("<repo>/tools/make_skyline.lua")
-- or in batch mode:  aseprite -b --script-param assets=assets --script tools/make_skyline.lua
--
-- 160x160, indexed with the game's 16 pens (Mode 0: each pixel is about twice
-- as wide as it is tall, so round things are drawn as tall ellipses). The
-- build turns assets/splash.png into SPLASH.BIN, 160 screen lines of 80 bytes.
--
-- Left to right: Mount Olympus across the Thermaic Gulf, the sun setting into
-- the sea, the Rotunda's minaret, the White Tower (with the flag), apartment
-- blocks (polykatoikies) with lit windows and solar water heaters on the
-- roofs. A neon UFADIKO sign hangs in the sky.

local OUT = ASSETS or (app.params and app.params.assets) or "assets"
local W, H = 160, 160
local HORIZON = 112

local PAL = {
  {0,0,0}, {0,0,128}, {0,0,255}, {128,0,0}, {255,0,0}, {255,128,0}, {255,255,0},
  {255,255,255}, {128,128,128}, {128,0,128}, {255,0,255}, {0,255,255}, {0,255,0},
  {255,128,128}, {0,128,128}, {128,128,0},
}

local spr = Sprite(W, H, ColorMode.INDEXED)
local pal = Palette(17)
for i = 1, 16 do
  local c = PAL[i]
  pal:setColor(i - 1, Color{ r = c[1], g = c[2], b = c[3], a = 255 })
end
pal:setColor(16, Color{ r = 0, g = 255, b = 128, a = 0 })    -- unused key
spr:setPalette(pal)
spr.transparentColor = 16       -- (index 0 is black, not "transparent")
local img = Image(W, H, ColorMode.INDEXED)
img:clear(0)

-- a small deterministic random generator (the picture must not change between runs)
local seed = 1982
local function rnd(n)
  seed = (seed * 1103515245 + 12345) % 2147483648
  return (seed // 65536) % n
end

local function px(x, y, c)
  if x >= 0 and x < W and y >= 0 and y < H then img:putPixel(x, y, c) end
end
local function rect(x0, y0, x1, y1, c)
  for y = y0, y1 do for x = x0, x1 do px(x, y, c) end end
end
local function get(x, y) return img:getPixel(x, y) end

-- sky: bands with a 2x2 checker between them
local SKY = {
  { 0, 0, 0 }, { 18, 0, 1 }, { 30, 1, 1 }, { 46, 1, 9 }, { 56, 9, 9 },
  { 68, 9, 3 }, { 76, 3, 3 }, { 82, 3, 4 }, { 90, 4, 5 }, { 98, 5, 5 },
  { 106, 5, 6 },
}
for i, band in ipairs(SKY) do
  local y1 = (SKY[i + 1] and SKY[i + 1][1] - 1) or HORIZON - 1
  for y = band[1], y1 do
    for x = 0, W - 1 do
      px(x, y, ((x + y) % 2 == 0) and band[2] or band[3])
    end
  end
end
-- stars
for _ = 1, 40 do
  local x, y = rnd(W), rnd(40)
  px(x, y, rnd(3) == 0 and 7 or 8)
end

-- the sun, half down into the sea, with synthwave gaps
local SX, RX, RY = 58, 15, 34
for y = HORIZON - RY, HORIZON - 1 do
  local dy = (HORIZON - y) / RY
  local half = math.floor(RX * math.sqrt(1 - dy * dy) + 0.5)
  local gap = (y == 100 or y == 104 or y == 107 or y == 109 or y == 111)
  if not gap then
    for x = SX - half, SX + half do
      px(x, y, (y < 96) and 6 or 5)
    end
  end
end

-- Mount Olympus across the gulf, snow lit pink
local function ridge(x)
  local peaks = { { 14, 90 }, { 26, 95 }, { 4, 100 }, { 40, 104 } }
  local top = HORIZON
  for _, p in ipairs(peaks) do
    local t = p[2] + math.abs(x - p[1]) * 0.9
    if t < top then top = t end
  end
  return math.floor(top)
end
for x = 0, 52 do
  local top = ridge(x)
  for y = top, HORIZON - 1 do
    local c = 9
    if y < top + 3 and top < 97 then c = 13 end
    if (x + y) % 2 == 0 and y > HORIZON - 5 then c = 1 end
    px(x, y, c)
  end
end

-- the sea
rect(0, HORIZON, W - 1, H - 1, 1)
for _ = 1, 140 do
  local x, y = rnd(W), HORIZON + 2 + rnd(H - HORIZON - 2)
  local len = 2 + rnd(4)
  for i = 0, len - 1 do px(x + i, y, 2) end
end
-- the sun's road on the water
for y = HORIZON + 1, H - 1, 2 do
  local depth = (y - HORIZON) / (H - HORIZON)
  local half = math.floor(RX * (1 - depth * 0.7))
  local x = SX - half
  while x <= SX + half do
    local len = 1 + rnd(4)
    local c = (rnd(3) == 0) and 6 or 5
    for i = 0, len - 1 do
      if x + i <= SX + half then px(x + i, y, c) end
    end
    x = x + len + 1 + rnd(2)
  end
end
-- a caique heading home
rect(18, 120, 30, 121, 0)
rect(20, 122, 28, 122, 0)
rect(22, 118, 25, 119, 7)
px(26, 119, 6)
px(23, 115, 8) px(23, 116, 8) px(23, 117, 8)

-- the promenade (Nea Paralia)
rect(74, HORIZON - 1, W - 1, HORIZON, 8)

-- polykatoikies: body, balconies, lit windows, solar heaters on the roof
local function block(x0, x1, top)
  rect(x0, top, x1, HORIZON - 2, 0)
  for y = top + 4, HORIZON - 4, 5 do                    -- balconies
    rect(x0, y, x1, y, 1)
  end
  for y = top + 2, HORIZON - 4, 5 do                    -- windows
    for x = x0 + 1, x1 - 1, 3 do
      local r = rnd(10)
      if r < 3 then
        px(x, y, 6) px(x, y + 1, 6)
      elseif r < 4 then
        px(x, y, 5) px(x, y + 1, 5)
      elseif r < 5 then
        px(x, y, 14) px(x, y + 1, 14)                   -- a television
      end
    end
  end
  for x = x0 + 1, x1 - 3, 5 do                          -- iliakos on the roof
    if rnd(2) == 0 then
      rect(x, top - 3, x + 2, top - 3, 8)
      px(x, top - 2, 2) px(x + 1, top - 2, 2) px(x + 2, top - 2, 8)
      px(x, top - 1, 8) px(x + 2, top - 1, 8)
    else
      px(x + 1, top - 1, 8) px(x + 1, top - 2, 8) px(x, top - 3, 8) px(x + 2, top - 3, 8)
    end
  end
end

-- the Rotunda's minaret, behind the blocks
rect(80, 52, 81, 90, 8)
px(80, 50, 8) px(81, 50, 8) px(80, 51, 8) px(81, 51, 8)
rect(79, 60, 82, 60, 7)
px(80, 48, 7)
-- the Rotunda's dome
for y = 78, 90 do
  local dy = (90 - y) / 12
  local half = math.floor(7 * math.sqrt(1 - dy * dy) + 0.5)
  for x = 86 - half, 86 + half do px(x, y, (x < 86) and 8 or 1) end
end

block(74, 90, 88)
block(118, 129, 80)
block(130, 141, 72)
block(142, 151, 90)
block(152, 159, 82)

-- the White Tower
local TX, TR = 105, 10
local function tower_shade(x, x0, x1)
  local t = (x - x0) / (x1 - x0)
  if t < 0.18 then return 13 end          -- sunset on its west side
  if t < 0.7 then return 7 end
  return 8
end
rect(TX - TR, 66, TX + TR, HORIZON - 2, 7)
for x = TX - TR, TX + TR do
  local c = tower_shade(x, TX - TR, TX + TR)
  for y = 66, HORIZON - 2 do px(x, y, c) end
end
for x = TX - TR, TX + TR, 3 do                      -- battlements
  rect(x, 62, x + 1, 65, tower_shade(x, TX - TR, TX + TR))
end
for _, wy in ipairs({ 74, 86, 98 }) do               -- window slits
  for _, wx in ipairs({ TX - 6, TX - 1, TX + 4 }) do
    px(wx, wy, 0) px(wx, wy + 1, 0) px(wx, wy + 2, 0)
  end
end
rect(TX - 2, 102, TX + 1, HORIZON - 2, 0)            -- the door
px(TX - 2, 102, tower_shade(TX - 2, TX - TR, TX + TR))
px(TX + 1, 102, tower_shade(TX + 1, TX - TR, TX + TR))
-- the turret on top
local QR = 4
for x = TX - QR, TX + QR do
  local c = tower_shade(x, TX - QR, TX + QR)
  for y = 52, 61 do px(x, y, c) end
end
for x = TX - QR, TX + QR, 2 do px(x, 50, tower_shade(x, TX - QR, TX + QR)) px(x, 51, tower_shade(x, TX - QR, TX + QR)) end
px(TX - 1, 55, 0) px(TX - 1, 56, 0) px(TX + 2, 55, 0) px(TX + 2, 56, 0)
-- the flag
rect(TX, 38, TX, 49, 8)
for y = 38, 42 do
  for x = TX + 1, TX + 6 do
    px(x, y, (y % 2 == 0) and 2 or 7)
  end
end
rect(TX + 1, 38, TX + 3, 40, 2)
px(TX + 2, 38, 7) px(TX + 2, 40, 7) px(TX + 1, 39, 7) px(TX + 3, 39, 7)

-- reflections of the tower and the windows in the water
for y = HORIZON + 1, H - 1, 2 do
  for x = TX - TR, TX + TR do
    if rnd(3) == 0 then px(x, y, 8) end
  end
  if y < HORIZON + 20 then
    for x = 118, 159 do
      if rnd(9) == 0 then px(x, y, 5) end
    end
  end
end

-- the neon sign: ARCADE TYCOON small, UFADIKO big (2x wide, 3x tall)
local FONT = {
  A = { "01110", "10001", "10001", "11111", "10001", "10001", "10001" },
  C = { "01110", "10001", "10000", "10000", "10000", "10001", "01110" },
  D = { "11110", "10001", "10001", "10001", "10001", "10001", "11110" },
  E = { "11111", "10000", "10000", "11110", "10000", "10000", "11111" },
  F = { "11111", "10000", "10000", "11110", "10000", "10000", "10000" },
  I = { "01110", "00100", "00100", "00100", "00100", "00100", "01110" },
  K = { "10001", "10010", "10100", "11000", "10100", "10010", "10001" },
  N = { "10001", "11001", "10101", "10011", "10001", "10001", "10001" },
  O = { "01110", "10001", "10001", "10001", "10001", "10001", "01110" },
  R = { "11110", "10001", "10001", "11110", "10100", "10010", "10001" },
  T = { "11111", "00100", "00100", "00100", "00100", "00100", "00100" },
  U = { "10001", "10001", "10001", "10001", "10001", "10001", "01110" },
  Y = { "10001", "10001", "01010", "00100", "00100", "00100", "00100" },
  [" "] = { "00000", "00000", "00000", "00000", "00000", "00000", "00000" },
}
local function text(s, x0, y0, sx, sy, gap, c)
  local x = x0
  for i = 1, #s do
    local g = FONT[s:sub(i, i)]
    for gy = 1, 7 do
      for gx = 1, 5 do
        if g[gy]:sub(gx, gx) == "1" then
          rect(x + (gx - 1) * sx, y0 + (gy - 1) * sy, x + gx * sx - 1, y0 + gy * sy - 1, c)
        end
      end
    end
    x = x + 5 * sx + gap
  end
end
local function width(s, sx, gap) return #s * (5 * sx + gap) - gap end

local big, bx = "UFADIKO", 0
bx = (W - width(big, 2, 2)) // 2
-- glow: draw the letters shifted around in dark magenta first
for _, d in ipairs({ { -1, 0 }, { 1, 0 }, { 0, -1 }, { 0, 1 } }) do
  text(big, bx + d[1], 14 + d[2], 2, 3, 2, 9)
end
text(big, bx, 14, 2, 3, 2, 10)
-- a hot line through the middle of each tube
for y = 14, 14 + 21 - 1 do
  for x = bx, bx + width(big, 2, 2) do
    if get(x, y) == 10 and (y - 14) % 3 == 1 and x % 2 == 0 then px(x, y, 13) end
  end
end
local small = "ARCADE TYCOON"
text(small, (W - width(small, 1, 1)) // 2, 4, 1, 1, 1, 11)

spr:newCel(spr.layers[1], 1, img, Point(0, 0))
spr:saveAs(OUT .. "/splash.aseprite")
spr:saveCopyAs(OUT .. "/splash.png")
print("wrote splash " .. W .. "x" .. H)
spr:close()
