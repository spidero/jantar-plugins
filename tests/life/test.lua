local h = ...
math.randomseed(7)

local p = h.load()
local a = h.board(p, "screensaver", 96, 54)
h.ok(h.count(a, "b") > 1000, "about a quarter of the cells is alive at first")
h.eq(h.count(a, "s"), 0, "all of them newly born")
h.eq(a.gap, true, "cells with gaps")
h.tick()
local b = h.board(p, "screensaver", 96, 54)
h.ok(b.data ~= a.data, "a generation later the board differs")
h.ok(h.count(b, "s") > 0 and h.count(b, "3") > 0, "some live on, some fade")
-- A small board soon repeats itself: it starts afresh instead of standing still.
p = h.load()
h.board(p, "screensaver", 5, 5)
local alive = 0
for _ = 1, 400 do
  h.tick()
  if h.count(h.board(p, "screensaver", 5, 5), "bs") > 0 then alive = alive + 1 end
end
h.ok(alive > 100, "a board that died starts afresh")

-- The panel has no board; every shape of monitor and a tile work.
h.eq(p.view("panel"), nil, "nothing on the panel")
for _, size in ipairs({ { 178, 100 }, { 54, 96 }, { 66, 40 }, { 380, 105 } }) do
  local q = h.load()
  local place = size[1] == 66 and "desktop" or "screensaver"
  for _ = 1, 60 do h.board(q, place, size[1], size[2]); h.tick() end
  h.ok(h.board(q, place, size[1], size[2]), size[1] .. " x " .. size[2] .. " cells")
end
