local h = ...
math.randomseed(5)

local p = h.load()
-- A shelf (the clock) in the middle of the board.
local W, H = 60, 40
local rows = {}
for y = 1, H do rows[y] = y == 20 and ("0"):rep(20) .. ("1"):rep(20) .. ("0"):rep(20) or ("0"):rep(W) end
local mask = table.concat(rows)
local function row(c, y) return c.data:sub((y - 1) * W + 1, y * W) end
local c
-- Until a good heap lies on the shelf (the streams wander).
local heap = 0
for _ = 1, 3000 do
  h.tick()
  c = h.board(p, "screensaver", W, H, mask)
  heap = select(2, row(c, 19):sub(21, 40):gsub("[^.]", ""))
  if heap >= 6 and row(c, H):find("[^.]") then break end
end
h.ok(heap >= 6, "sand lies on the panel")
h.eq(select(2, row(c, 20):sub(21, 40):gsub("[^.]", "")), 0, "none inside it")
-- The panel moved away: what lay on it falls.
local before = select(2, row(c, 19):gsub("[^.]", ""))
local none = ("0"):rep(W * H)
for _ = 1, 12 do h.board(p, "screensaver", W, H, none); h.tick() end
c = h.board(p, "screensaver", W, H, none)
h.ok(select(2, row(c, 19):gsub("[^.]", "")) < before, "without the panel it falls")
-- Full: the bottom opens, all of it runs out and it starts again.
local most, least_after = 0, math.huge
for _ = 1, 3000 do
  h.tick()
  local n = h.count(h.board(p, "screensaver", W, H, mask), "abcde")
  if n > most then most, least_after = n, math.huge end
  least_after = math.min(least_after, n)
end
h.ok(most > W * H * 0.4 and most < W * H * 0.6, "dunes up to about half of the board")
h.ok(least_after < 40, "then it runs out")

-- The panel has no board; every shape of monitor and a tile work.
h.eq(p.view("panel"), nil, "nothing on the panel")
for _, size in ipairs({ { 178, 100 }, { 54, 96 }, { 66, 40 }, { 380, 105 } }) do
  local q = h.load()
  local place = size[1] == 66 and "desktop" or "screensaver"
  for _ = 1, 60 do h.board(q, place, size[1], size[2]); h.tick() end
  h.ok(h.board(q, place, size[1], size[2]), size[1] .. " x " .. size[2] .. " cells")
end
