local h = ...
math.randomseed(2)

local p = h.load()
local a = h.board(p, "screensaver", 192, 108)
h.eq(h.count(a, "."), 0, "water everywhere")
h.ok(h.count(a, "sS") > 500 and h.count(a, "gGh") > 50, "sand and weeds")
local shoal, reef, bubbles, moved, last = 0, 0, 0, 0, a.data
for _ = 1, 500 do
  h.tick()
  local c = h.board(p, "screensaver", 192, 108)
  shoal, reef = math.max(shoal, h.count(c, "ab")), math.max(reef, h.count(c, "tTrR"))
  bubbles = math.max(bubbles, h.count(c, "o"))
  if c.data ~= last then moved = moved + 1 end
  last = c.data
end
h.ok(shoal > 60, "a shoal")
h.ok(reef > 40, "larger fish")
h.ok(bubbles > 3, "bubbles")
h.eq(moved, 500, "it never stands still")
p = h.load({ fish = 1 })
h.board(p, "screensaver", 192, 108)
h.tick()
h.ok(h.count(h.board(p, "screensaver", 192, 108), "ab") < 20, "one fish in the shoal")

-- The panel has no board; every shape of monitor and a tile work.
h.eq(p.view("panel"), nil, "nothing on the panel")
for _, size in ipairs({ { 178, 100 }, { 54, 96 }, { 66, 40 }, { 380, 105 } }) do
  local q = h.load()
  local place = size[1] == 66 and "desktop" or "screensaver"
  for _ = 1, 60 do h.board(q, place, size[1], size[2]); h.tick() end
  h.ok(h.board(q, place, size[1], size[2]), size[1] .. " x " .. size[2] .. " cells")
end
