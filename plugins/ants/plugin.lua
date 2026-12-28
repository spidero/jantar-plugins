-- An ant colony. Ants leave the nest and wander; one that finds food carries a piece home
-- and leaves a scent on its way, stronger near the food. The others follow a scent they
-- meet, so paths appear, grow and, once the food is gone, fade away.
-- [plugins.ants] ants = 150
local p = { rows = 90 }
local W, H, place
local count = 150
local ants, food, scent = {}, {}, {}
local piles, nest = {}, nil
local floor, random, max, min = math.floor, math.random, math.max, math.min
local DX = { [0] = 1, 1, 0, -1, -1, -1, 0, 1 }
local DY = { [0] = 0, 1, 1, 1, 0, -1, -1, -1 }
local colors = {
  ["1"] = "accent1c", ["2"] = "accent38", ["3"] = "accent60", ["4"] = "accent90",
  n = "#b5652ad0", N = "#7a3d17e0", a = "#fff1dcff", c = "#ffd23fff", f = "#8fc95ce6", F = "#6aa83fe6",
}
local data

-- A new pile of food, away from the nest and the other piles.
local function new_pile(k)
  local r = max(2, floor(H / 28))
  local x, y
  for _ = 1, 40 do
    x, y = random(r + 2, W - r - 1), random(r + 2, H - r - 1)
    local ok = (x - nest.x) ^ 2 + (y - nest.y) ^ 2 > (H / 3) ^ 2
    for i, o in pairs(piles) do
      if i ~= k and (x - o.x) ^ 2 + (y - o.y) ^ 2 < (H / 4) ^ 2 then ok = false end
    end
    if ok then break end
  end
  local left = 0
  for dy = -r, r do
    for dx = -r, r do
      if dx * dx + dy * dy <= r * r + 1 then
        food[(y + dy - 1) * W + x + dx] = k
        left = left + 1
      end
    end
  end
  piles[k] = { x = x, y = y, left = left }
end

local function reset()
  ants, food, scent, piles = {}, {}, {}, {}
  for i = 1, W * H do scent[i] = 0 end
  nest = { x = floor(W * (0.3 + random() * 0.4)), y = floor(H * (0.72 + random() * 0.12)), r = max(2, floor(H / 25)) }
  for k = 1, 4 do new_pile(k) end
  local n = place == "desktop" and max(10, count // 5) or count
  for i = 1, n do ants[i] = { x = nest.x, y = nest.y, d = random(0, 7), wait = random(0, 120) } end
end

-- The direction (0-7) from one place towards another.
local function towards(dx, dy)
  return floor(math.atan(dy, dx) / (math.pi / 4) + 0.5) % 8
end

local function smell(x, y)
  if x < 1 or y < 1 or x > W or y > H then return -1 end
  return scent[(y - 1) * W + x]
end

local function move(a)
  if a.wait > 0 then a.wait = a.wait - 1 return end
  local home = (a.x - nest.x) ^ 2 + (a.y - nest.y) ^ 2
  if a.load then
    if home <= nest.r ^ 2 then
      -- Home: the piece is put down, back along the path.
      a.load, a.d, a.wait = nil, (a.d + 4) % 8, random(0, 6)
      return
    end
    local i = (a.y - 1) * W + a.x
    scent[i] = min(1, scent[i] + a.load)
    a.load = max(a.load * 0.99, 0.05)
    a.d = towards(nest.x - a.x, nest.y - a.y)
    if random(4) == 1 then a.d = (a.d + random(-1, 1)) % 8 end
  else
    -- Three cells ahead, two steps away: the strongest scent wins.
    local best, to = 0.03, nil
    for t = -1, 1 do
      local d = (a.d + t) % 8
      local s = max(smell(a.x + DX[d], a.y + DY[d]), smell(a.x + 2 * DX[d], a.y + 2 * DY[d]))
      if s > best then best, to = s, d end
    end
    if to and random(12) > 1 then
      a.d = to
      -- A scent leads away from the nest: turn round when walking back along it.
      if home > (nest.r + 3) ^ 2 and random(6) == 1 then
        local away = towards(a.x - nest.x, a.y - nest.y)
        if (a.d - away) % 8 == 4 then a.d = away end
      end
    elseif random(5) == 1 then
      a.d = (a.d + random(-1, 1)) % 8
    end
  end
  local x, y = a.x + DX[a.d], a.y + DY[a.d]
  if x < 1 or y < 1 or x > W or y > H then
    a.d = (a.d + random(3, 5)) % 8
    return
  end
  a.x, a.y = x, y
  local i = (y - 1) * W + x
  local k = food[i]
  if k and not a.load then
    food[i] = nil
    a.load, a.d = 0.5, (a.d + 4) % 8
    local pile = piles[k]
    pile.left = pile.left - 1
    if pile.left <= 0 then new_pile(k) end
  end
end

local function draw()
  local out, s = {}, scent
  for i = 1, W * H do
    local v = s[i]
    if v > 0.02 then
      s[i] = v * 0.988
      out[i] = v > 0.6 and "4" or v > 0.3 and "3" or v > 0.12 and "2" or "1"
    else
      s[i] = 0
      out[i] = "."
    end
  end
  for i in pairs(food) do out[i] = i % 3 == 0 and "F" or "f" end
  local r = nest.r
  for dy = -r, r do
    for dx = -r, r do
      local d = dx * dx + dy * dy
      if d <= r * r + 1 then out[(nest.y + dy - 1) * W + nest.x + dx] = d <= 2 and "N" or "n" end
    end
  end
  for _, a in ipairs(ants) do
    if a.wait == 0 then out[(a.y - 1) * W + a.x] = a.load and "c" or "a" end
  end
  data = table.concat(out)
end

local function run()
  jantar.timer(place == "desktop" and 0.25 or 0.1, function()
    for _, a in ipairs(ants) do move(a) end
    draw()
    run()
  end)
end

function p.init(cfg)
  count = min(max(floor(tonumber(cfg.ants) or 150), 20), 400)
end

function p.view(where, _, board)
  if not board then return nil end
  if board.width ~= W or board.height ~= H then
    local first = not W
    W, H, place = board.width, board.height, where
    reset()
    draw()
    if first then run() end
  end
  return { cells = { width = W, height = H, data = data, colors = colors } }
end

return p
