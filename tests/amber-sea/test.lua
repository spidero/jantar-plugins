local h = ...
math.randomseed(4)

local p = h.load()
local W, H = 160, 90
h.eq(h.count(h.board(p, "screensaver", W, H), "."), 0, "sea and sand everywhere")
local low, high, amber, wet = math.huge, 0, 0, 0
for _ = 1, 400 do
  h.tick()
  local c = h.board(p, "screensaver", W, H)
  local sea = h.count(c, "1234fF")
  low, high = math.min(low, sea), math.max(high, sea)
  amber, wet = math.max(amber, h.count(c, "abdh")), math.max(wet, h.count(c, "wx"))
end
h.ok(high > low * 1.3, "the waves come and go")
h.ok(amber > 20, "amber on the sand")
h.ok(wet > 500, "the sand stays wet behind a wave")

-- The panel has no board; every shape of monitor and a tile work.
h.eq(p.view("panel"), nil, "nothing on the panel")
for _, size in ipairs({ { 178, 100 }, { 54, 96 }, { 66, 40 }, { 380, 105 } }) do
  local q = h.load()
  local place = size[1] == 66 and "desktop" or "screensaver"
  for _ = 1, 60 do h.board(q, place, size[1], size[2]); h.tick() end
  h.ok(h.board(q, place, size[1], size[2]), size[1] .. " x " .. size[2] .. " cells")
end
