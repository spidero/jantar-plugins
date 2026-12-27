local h = ...
math.randomseed(6)

local W, H = 60, 40
local rows = {}
for y = 1, H do rows[y] = y == 20 and ("0"):rep(20) .. ("1"):rep(20) .. ("0"):rep(20) or ("0"):rep(W) end
local mask, none = table.concat(rows), ("0"):rep(W * H)
local function row(c, y) return c.data:sub((y - 1) * W + 1, y * W) end
local function lies(s) return select(2, s:gsub("[st]", "")) end
local p = h.load({ amount = 3 })
local c
h.board(p, "screensaver", W, H, mask)
for _ = 1, 400 do h.tick(); c = h.board(p, "screensaver", W, H, mask) end
h.ok(lies(row(c, 19)) > 10, "snow lies on the panel")
h.eq(lies(row(c, 20):sub(21, 40)), 0, "none inside it")
h.eq(lies(row(c, 14)), 0, "not too deep there")
h.ok(lies(row(c, H)) > 20, "and on the ground")
-- The clock's digits changed: the snow on them falls.
for _ = 1, 30 do h.board(p, "screensaver", W, H, none); h.tick() end
c = h.board(p, "screensaver", W, H, none)
h.eq(lies(row(c, 19)), 0, "without the panel it falls")
-- It never fills the screen.
for _ = 1, 3000 do h.tick() end
c = h.board(p, "screensaver", W, H, none)
h.ok(h.count(c, "st") < W * H * 0.2, "deep snow melts")
local light, heavy = h.load({ amount = 1 }), h.load({ amount = 3 })
h.ok(h.count(h.board(light, "screensaver", W, H), "abc") < h.count(h.board(heavy, "screensaver", W, H), "abc"),
  "the setting: more or fewer flakes")

-- The panel has no board; every shape of monitor and a tile work.
h.eq(p.view("panel"), nil, "nothing on the panel")
for _, size in ipairs({ { 178, 100 }, { 54, 96 }, { 66, 40 }, { 380, 105 } }) do
  local q = h.load()
  local place = size[1] == 66 and "desktop" or "screensaver"
  for _ = 1, 60 do h.board(q, place, size[1], size[2]); h.tick() end
  h.ok(h.board(q, place, size[1], size[2]), size[1] .. " x " .. size[2] .. " cells")
end
