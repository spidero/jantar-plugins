local h = ...
-- A clock the test moves: the plugin gets os.date when it is loaded.
local real = os.date
local minute = 0
os.date = function() return { min = minute, sec = 0 } end

local W, H = 160, 90
-- Sand above and below the middle.
local function sand()
  local p = h.load()
  local c = h.board(p, "screensaver", W, H)
  local half = (H // 2 - 1) * W
  local function n(s) return select(2, s:gsub("[abc]", "")) end
  return n(c.data:sub(1, half)), n(c.data:sub(half + 1)), p
end
minute = 0
local up, down, p = sand()
h.ok(up > 300 and down < 60, "a full hour: the sand is above (only the stream below)")
minute = 30
local up2, down2 = sand()
h.ok(math.abs(up2 - up / 2) < 20 and down2 > up / 2 - 60, "half past: half of it")
minute = 59
local up3, down3 = sand()
h.ok(up3 < up / 20 and down3 > up * 0.9, "just before the hour: nearly all below")
-- It runs while it is shown, and a new hour turns it over within seconds.
minute = 0
for _ = 1, 40 do h.tick() end
local c = h.board(p, "screensaver", W, H)
h.ok(h.count(c, "abc") >= up, "the hour turned: all the sand is there")

-- The panel has no board; every shape of monitor and a tile work.
h.eq(p.view("panel"), nil, "nothing on the panel")
for _, size in ipairs({ { 178, 100 }, { 54, 96 }, { 66, 40 }, { 380, 105 } }) do
  local q = h.load()
  local place = size[1] == 66 and "desktop" or "screensaver"
  for _ = 1, 60 do h.board(q, place, size[1], size[2]); h.tick() end
  h.ok(h.board(q, place, size[1], size[2]), size[1] .. " x " .. size[2] .. " cells")
end

os.date = real
