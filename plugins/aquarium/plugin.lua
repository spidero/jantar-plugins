-- An aquarium: a shoal of small fish, a few larger ones, bubbles and swaying weeds over a
-- sandy bottom, in water that gets darker with depth.
-- [plugins.aquarium] fish = 14   (in the shoal)
local p = { rows = 108 }
local W, H, place
local count = 14
local floor, random, sin, max, min = math.floor, math.random, math.sin, math.max, math.min
local base, shoal, big, bubbles, weeds = {}, {}, {}, {}, {}
local leader, time = nil, 0
local colors = {
  ["1"] = "#1f6f9150", ["2"] = "#1a628560", ["3"] = "#15557870", ["4"] = "#10486a80",
  ["5"] = "#0c3b5b90", ["6"] = "#082f4ca0", s = "#c9a063e0", S = "#a88148e6", l = "#bfe9ff70",
  o = "#d8f3ffa0", g = "#3f8f5ae0", G = "#2f7348e0", h = "#57a86ce0",
  a = "#f2b25cff", b = "#ffd58aff", d = "#c4752fff", e = "#1a1a1aff", w = "#ffffffff",
  t = "#4fc3d9ff", T = "#2b94abff", r = "#e8664aff", R = "#b84430ff", y = "#ffe27aff",
}
-- Pictures looking right; "." is clear.
local pictures = {
  small = {
    { "a..bb..", "aabbbbe", "a..dd.." },
    { ".a.bb..", "aabbbbe", ".a.dd.." },
  },
  reef = {
    { "t....ttt....", "tt.ttyyttt..", "ttttttyytewt", ".TTttyyttttt", "TT.TTTttTT..", "T....TTT...." },
    { ".t...ttt....", ".tttttyyttt.", "ttttttyytewt", ".TTttyyttttt", ".TTTTTttTT..", ".T...TTT...." },
  },
  red = {
    { "r...rrrr...", "rr.rrrrrrr.", "rrrrwrrrrew", "RR.RRwRRRR.", "R...RRRR..." },
    { ".r..rrrr...", ".rrrrrrrrr.", "rrrrwrrrrew", ".RRRRwRRRR.", ".R..RRRR..." },
  },
}
-- The same pictures looking left.
for _, frames in pairs(pictures) do
  frames.left = {}
  for f, rows in ipairs(frames) do
    local m = {}
    for k, row in ipairs(rows) do m[k] = row:reverse() end
    frames.left[f] = m
  end
end
local data

local function blit(out, frames, f, right, x, y)
  local rows = (right and frames or frames.left)[f]
  x, y = floor(x), floor(y)
  for dy, row in ipairs(rows) do
    local at = y + dy - 1
    if at >= 1 and at <= H then
      for dx = 1, #row do
        local px = x + dx - 1
        if px >= 1 and px <= W then
          local c = row:sub(dx, dx)
          if c ~= "." then out[(at - 1) * W + px] = c end
        end
      end
    end
  end
end

local function build()
  base, shoal, big, bubbles, weeds = {}, {}, {}, {}, {}
  for y = 1, H do
    local band = tostring(min(6, 1 + (y - 1) * 6 // H))
    for x = 1, W do base[(y - 1) * W + x] = band end
  end
  for x = 1, W do
    -- Low dunes on the bottom.
    local d = floor(H * 0.07 + sin(x * 0.07) * H * 0.012 + sin(x * 0.023 + 2) * H * 0.02)
    for y = H - max(d, 1), H do base[(y - 1) * W + x] = (y == H - max(d, 1) or random(7) > 1) and "s" or "S" end
  end
  local tile = place == "desktop"
  for i = 1, tile and 3 or max(5, W // 16) do
    weeds[i] = { x = random(2, W - 2), h = random(floor(H * 0.12), floor(H * 0.34)), p = random() * 6, c = random(2) == 1 }
  end
  leader = { x = W * random(), y = H * 0.4, v = 0.9 }
  for i = 1, tile and 4 or count do
    shoal[i] = { dx = (random() - 0.5) * (12 + count * 1.6), dy = (random() - 0.5) * (6 + count * 0.8), p = random() * 6,
                 x = leader.x, y = leader.y, right = true }
  end
  for i = 1, tile and 1 or max(2, W // 60) do
    big[i] = { kind = i % 2 == 1 and pictures.reef or pictures.red, x = random() * W, y = H * (0.15 + 0.6 * random()),
               v = (0.25 + random() * 0.3) * (random(2) == 1 and 1 or -1), p = random() * 6 }
  end
end

local function step()
  time = time + 0.1
  leader.x = leader.x + leader.v
  leader.y = H * 0.42 + sin(time * 0.21) * H * 0.22 + sin(time * 0.083) * H * 0.08
  if leader.x > W - 4 then leader.v = -0.9 elseif leader.x < 4 then leader.v = 0.9 end
  for _, f in ipairs(shoal) do
    local tx = leader.x + f.dx + sin(time * 0.7 + f.p) * 3
    local ty = leader.y + f.dy + sin(time * 0.9 + f.p * 2) * 2
    local vx = max(-1.6, min(1.6, (tx - f.x) * 0.12))
    f.x, f.y = f.x + vx, f.y + max(-0.8, min(0.8, (ty - f.y) * 0.1))
    if vx > 0.15 then f.right = true elseif vx < -0.15 then f.right = false end
  end
  for _, f in ipairs(big) do
    f.x = f.x + f.v
    f.y = f.y + sin(time * 0.4 + f.p) * 0.12
    if f.x > W + 8 and f.v > 0 or f.x < -20 and f.v < 0 then
      f.v, f.y = -f.v, H * (0.12 + 0.62 * random())
    end
    if random(90) == 1 then
      bubbles[#bubbles + 1] = { x = f.x + (f.v > 0 and 12 or -1), y = f.y + 2, p = random() * 6, r = 1 }
    end
  end
  if #bubbles < 24 and random(14) == 1 then
    bubbles[#bubbles + 1] = { x = random(W), y = H * 0.93, p = random() * 6, r = random(3) == 1 and 2 or 1 }
  end
  for i = #bubbles, 1, -1 do
    local b = bubbles[i]
    b.y = b.y - 0.5 - b.r * 0.15
    if b.y < 3 then table.remove(bubbles, i) end
  end
end

local function draw()
  local out = table.move(base, 1, W * H, 1, {})
  -- Light on the surface.
  for x = 1, W do
    local y = floor(2 + sin(x * 0.11 + time * 0.8) + sin(x * 0.043 - time * 0.5))
    out[(max(y, 0)) * W + x] = "l"
  end
  for _, w in ipairs(weeds) do
    for k = 0, w.h do
      local x = floor(w.x + sin(time * 0.6 + w.p + k * 0.13) * k * 0.09 + 0.5)
      local y = floor(H * 0.95) - k
      local c = k % 5 == 2 and "h" or w.c and "g" or "G"
      if x >= 1 and x <= W then out[(y - 1) * W + x] = c end
      -- Leaves on both sides in turn.
      local leaf = x + (k // 3 % 2 == 0 and 1 or -1)
      if k % 3 ~= 0 and leaf >= 1 and leaf <= W then out[(y - 1) * W + leaf] = c end
    end
  end
  local flap = floor(time * 4)
  for _, f in ipairs(big) do blit(out, f.kind, (floor(time * 2.5 + f.p)) % 2 + 1, f.v > 0, f.x, f.y) end
  for i, f in ipairs(shoal) do blit(out, pictures.small, (flap + i) % 2 + 1, f.right, f.x, f.y) end
  for _, b in ipairs(bubbles) do
    local x, y = floor(b.x + sin(time * 1.6 + b.p) * 1.2), floor(b.y)
    for dy = 0, b.r - 1 do
      for dx = 0, b.r - 1 do
        if x + dx >= 1 and x + dx <= W and y + dy >= 1 and y + dy <= H then out[(y + dy - 1) * W + x + dx] = "o" end
      end
    end
  end
  data = table.concat(out)
end

local function run()
  jantar.timer(place == "desktop" and 0.25 or 0.1, function() step(); draw(); run() end)
end

function p.init(cfg)
  count = min(max(floor(tonumber(cfg.fish) or 14), 1), 40)
end

function p.view(where, _, board)
  if not board then return nil end
  if board.width ~= W or board.height ~= H then
    local first = not W
    W, H, place = board.width, board.height, where
    build()
    draw()
    if first then run() end
  end
  return { cells = { width = W, height = H, data = data, colors = colors, shade = false } }
end

return p
