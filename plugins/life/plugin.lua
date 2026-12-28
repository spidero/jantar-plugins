-- Conway's Game of Life: a cell is born with three neighbours and lives on with two or
-- three. New cells light up, settle in amber and fade in the theme's accent after their
-- death. The board wraps around; when it only repeats itself, or after some minutes, it
-- starts afresh, so nothing burns into a screen.
local p = { rows = 54 }
local W, H, place
local alive, look = {}, {}
local seen, order, age = {}, {}, 0
local REMEMBER = 30      -- boards: blinkers, pulsars and pentadecathlons repeat within it
local MAX_AGE = 1500     -- generations
local glyph = { [0] = ".", "1", "2", "3", "s", "b" }   -- empty, fading (1-3), settled, born
local colors = {
  ["1"] = "accent12", ["2"] = "accent26", ["3"] = "accent42",
  s = "#f2b25c78", b = "#fff1dc96",
}
local data

local function draw()
  local out = {}
  for i = 1, W * H do
    local l = look[i]
    if alive[i] == 1 then
      l = l >= 4 and 4 or 5
    else
      l = math.min(l, 4) - 1
      if l < 0 then l = 0 end
    end
    look[i] = l
    out[i] = glyph[l]
  end
  data = table.concat(out)
end

local function restart()
  for i = 1, W * H do alive[i] = math.random(4) == 1 and 1 or 0 end
  seen, order, age = {}, {}, 0
  draw()
end

local function step()
  local a, n = alive, {}
  for y = 0, H - 1 do
    local up, row, down = ((y - 1) % H) * W, y * W, ((y + 1) % H) * W
    for x = 1, W do
      local l, r = x > 1 and x - 1 or W, x < W and x + 1 or 1
      local s = a[up + l] + a[up + x] + a[up + r] + a[row + l] + a[row + r]
        + a[down + l] + a[down + x] + a[down + r]
      n[row + x] = (s == 3 or (s == 2 and a[row + x] == 1)) and 1 or 0
    end
  end
  alive = n
  age = age + 1
  local key = table.concat(n)
  if age >= MAX_AGE or seen[key] then return restart() end
  seen[key] = true
  order[#order + 1] = key
  if #order > REMEMBER then seen[table.remove(order, 1)] = nil end
  draw()
end

local function run()
  jantar.timer(place == "desktop" and 0.6 or 0.3, function() step(); run() end)
end

function p.view(where, _, board)
  if not board then return nil end
  if board.width ~= W or board.height ~= H then
    local first = not W
    W, H, place = board.width, board.height, where
    alive, look = {}, {}
    for i = 1, W * H do look[i] = 0 end
    restart()
    if first then run() end
  end
  return { cells = { width = W, height = H, data = data, colors = colors, gap = true } }
end

return p
