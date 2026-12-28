-- Amber on a Baltic beach, seen from above: waves run up the sand and draw back, leave it
-- wet, and now and then leave a lump of amber behind, until a higher wave takes it again.
local p = { rows = 90 }
local W, H, place
local floor, random, sin, max, min = math.floor, math.random, math.sin, math.max, math.min
local edge, wet, foam, grain = {}, {}, {}, {}
local lumps, time = {}, 0
local reach, wave = 0, 0
local colors = {
  ["1"] = "#0f4a66d8", ["2"] = "#17607ed8", ["3"] = "#2b7f98d0", ["4"] = "#63b0bcc8",
  f = "#f4fbfce6", F = "#d6edf0b0",
  s = "#b3986ae0", S = "#a98d5fe0", w = "#806642e0", x = "#987c52e0",
  a = "#f2a93bff", b = "#ffcf70ff", d = "#b8651cff", h = "#fff3d0ff",
}
local shapes = {
  { ".ab.", "aahb", "daab", ".dd." },
  { "ahb", "daa", ".d." },
  { ".aab", "dahb", ".dda" },
  { "ab", "da" },
  { "aabb.", "dahbb", ".daab", "..dd." },
}
local data

-- How far the water reaches in column x with the wave at `at` (rows from the top).
local function shore(x, at)
  return at + sin(x * 0.045 + wave * 1.7) * H * 0.035 + sin(x * 0.11 - wave * 2.3) * H * 0.018
    + sin(x * 0.021 + wave) * H * 0.03
end

local function lump()
  -- At the wave's highest line, on the sand.
  local s = shapes[random(#shapes)]
  local x = random(2, max(3, W - 6))
  local y = floor(shore(x, reach)) - random(1, 3)
  if y > 3 and y < H - 5 then lumps[#lumps + 1] = { x = x, y = y, s = s, age = 0, glint = random(0, 90) } end
end

local function new_wave()
  wave = wave + 1
  reach = H * (0.52 + random() * 0.2)
  if random(5) == 1 then reach = H * 0.8 end
end

local function step()
  time = time + 0.1
  -- Up quickly, back slowly.
  local period = 9
  local t = (time % period) / period
  if time // period ~= (time - 0.1) // period then new_wave() end
  local low = H * 0.36
  local s = t < 0.38 and sin(t / 0.38 * math.pi / 2) or (1 + math.cos((t - 0.38) / 0.62 * math.pi)) / 2
  local at = low + (reach - low) * s
  local turned = t >= 0.38 and t - 0.1 / period < 0.38
  for x = 1, W do
    local y = shore(x, at)
    if y >= edge[x] then foam[x] = 3 else foam[x] = max(1, foam[x] - 0.05) end
    edge[x] = y
    -- The sand dries slowly.
    wet[x] = max(y, wet[x] - H * 0.0011)
  end
  -- A wave that covers a lump takes it along, most of the time.
  for i = #lumps, 1, -1 do
    local l = lumps[i]
    l.age = l.age + 1
    if l.age > 40 and edge[min(l.x + 1, W)] > l.y + 4 and random(25) == 1 then table.remove(lumps, i) end
  end
  if turned and #lumps < (place == "desktop" and 4 or 14) then
    for _ = 1, random(0, 3) do lump() end
  end
end

local function draw()
  local out = {}
  for x = 1, W do
    local e, w, fo = floor(edge[x]), floor(wet[x]), foam[x]
    local swell = sin(x * 0.06 + time * 0.7) * 2 + sin(x * 0.031 - time * 0.45) * 2
    for y = 1, H do
      local i = (y - 1) * W + x
      local c
      local depth = e - y
      if depth >= 0 then
        if depth < fo then
          c = depth < 1 and "f" or "F"
        else
          local d = depth + swell
          c = d > H * 0.34 and "1" or d > H * 0.2 and "2" or d > H * 0.07 and "3" or "4"
          -- Crests further out.
          if d > H * 0.1 and (d + time * 2.2) % 13 < 1 and (x + floor(d) * 7) % 23 > 6 then c = "F" end
        end
      elseif y < w then
        c = w - y < 3 and "x" or "w"
      else
        c = grain[i]
      end
      out[i] = c
    end
  end
  for _, l in ipairs(lumps) do
    -- Under water a lump is seen through it only near the edge.
    if edge[min(l.x + 1, W)] < l.y + 5 then
      for dy, row in ipairs(l.s) do
        for dx = 1, #row do
          local c = row:sub(dx, dx)
          local px, py = l.x + dx - 1, l.y + dy - 1
          if c ~= "." and px <= W and py <= H then
            if (l.age + l.glint) % 90 < 5 and c == "b" then c = "h" end
            out[(py - 1) * W + px] = c
          end
        end
      end
    end
  end
  data = table.concat(out)
end

local function build()
  edge, wet, foam, grain, lumps, time = {}, {}, {}, {}, {}, 0
  for i = 1, W * H do grain[i] = random(6) == 1 and "S" or "s" end
  for x = 1, W do edge[x], wet[x], foam[x] = H * 0.36, H * 0.6, 1 end
  new_wave()
  for _ = 1, place == "desktop" and 2 or 6 do lump() end
end

local function run()
  jantar.timer(place == "desktop" and 0.3 or 0.1, function() step(); draw(); run() end)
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
