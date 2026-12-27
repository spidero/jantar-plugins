local h = ...
math.randomseed(3)

local p = h.load()
local a = h.board(p, "screensaver", 160, 90)
h.ok(h.count(a, "fF") > 50 and h.count(a, "nN") > 10, "food and a nest")
local food = h.count(a, "fF")
local carried, trail = 0, 0
for _ = 1, 600 do
  h.tick()
  local c = h.board(p, "screensaver", 160, 90)
  carried = math.max(carried, h.count(c, "c"))
  trail = math.max(trail, h.count(c, "1234"))
end
h.ok(carried > 0, "ants carry food")
h.ok(trail > 100, "and leave a scent")
h.ok(h.count(h.board(p, "screensaver", 160, 90), "fF") ~= food, "the food gets less")
-- The setting, also out of its range.
for _, n in ipairs({ 20, 5000 }) do
  p = h.load({ ants = n })
  h.board(p, "screensaver", 160, 90)
  for _ = 1, 130 do h.tick() end
  local seen = h.count(h.board(p, "screensaver", 160, 90), "ac")
  h.ok(seen > 0 and seen <= 400, n .. " ants: " .. seen .. " seen")
end

-- The panel has no board; every shape of monitor and a tile work.
h.eq(p.view("panel"), nil, "nothing on the panel")
for _, size in ipairs({ { 178, 100 }, { 54, 96 }, { 66, 40 }, { 380, 105 } }) do
  local q = h.load()
  local place = size[1] == 66 and "desktop" or "screensaver"
  for _ = 1, 60 do h.board(q, place, size[1], size[2]); h.tick() end
  h.ok(h.board(q, place, size[1], size[2]), size[1] .. " x " .. size[2] .. " cells")
end
