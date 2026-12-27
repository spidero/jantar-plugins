-- An hourglass that runs for exactly an hour: at every full hour it is turned over. The
-- sand shows how much of the hour is gone.
local p = { rows = 90 }
local W, H, place
local floor, abs, max, min = math.floor, math.abs, math.max, math.min
local base, glass = {}, {}       -- the picture without sand; the glass's shape by row
local grain = {}                 -- the color of the sand in each cell
local upper, lower = {}, {}      -- the bulbs' cells, in the order they empty and fill
local cx, top, neck, bottom
local sand = { "a", "a", "b", "a", "c" }
local shown, frame = nil, 0
local colors = {
  g = "#ffffff5c", i = "#ffffff12", w = "#7a4a22f0", W = "#a86a35f0",
  a = "#f2b25cf0", b = "#e09a45f0", c = "#ffd58af0",
}
local data

local function put(t, x, y, c)
  if x >= 1 and x <= W and y >= 1 and y <= H then t[(y - 1) * W + x] = c end
end

local function build()
  base, upper, lower = {}, {}, {}
  for i = 1, W * H do base[i], grain[i] = ".", sand[math.random(#sand)] end
  local h = floor(H * (place == "desktop" and 0.86 or 0.62) / 2)
  local r = floor(h * 0.62)
  -- Beside the clock in the middle, when there is room.
  cx = (place == "desktop" or W < 3 * r + 60) and floor(W / 2) or floor(W * 0.82)
  neck = floor(H / 2)
  top, bottom = neck - h, neck + h
  for y = top, bottom do
    -- Half the inside's width: round bulbs, one cell at the neck.
    local t = abs(y - neck) / h
    local half = max(0, floor(r * math.sin(min(t * 1.25, 1) * math.pi / 2) ^ 1.3 * (t > 0.85 and 1 - (t - 0.85) * 1.2 or 1) + 0.5))
    glass[y] = half
    for x = cx - half, cx + half do
      put(base, x, y, "i")
      if y < neck and y > top + 1 then
        -- The surface sinks in the middle first.
        upper[#upper + 1] = { i = (y - 1) * W + x, k = y - (half - abs(x - cx)) * 0.35 }
      elseif y > neck and y < bottom then
        -- A cone grows from the bottom.
        lower[#lower + 1] = { i = (y - 1) * W + x, k = -y + abs(x - cx) * 0.6 }
      end
    end
  end
  for y = top, bottom do
    for x = cx - glass[y] - 1, cx + glass[y] + 1 do
      local edge = abs(x - cx) > glass[y]
      if edge then put(base, x, y, "g") end
    end
    -- Steps of the outline: no holes where it widens by more than a cell.
    local up = glass[y - 1]
    if up then
      for d = min(up, glass[y]) + 1, max(up, glass[y]) do
        local row = up > glass[y] and y or y - 1
        put(base, cx - d - 1, row, "g")
        put(base, cx + d + 1, row, "g")
      end
    end
  end
  -- The wooden ends.
  local ends = r + 2
  for x = cx - ends, cx + ends do
    put(base, x, top - 1, "W"); put(base, x, top, "w")
    put(base, x, bottom, "W"); put(base, x, bottom + 1, "w")
  end
  local by = function(a, b) if a.k ~= b.k then return a.k < b.k end return a.i < b.i end
  table.sort(upper, by)
  table.sort(lower, by)
  -- As much sand as three quarters of a bulb holds.
  local n = floor(min(#upper, #lower) * 0.75)
  -- The upper bulb holds its lowest cells, the lower one fills up from the first.
  upper = table.move(upper, #upper - n + 1, #upper, 1, {})
  lower = table.move(lower, 1, n, 1, {})
end

-- How much of this hour is gone, 0 to 1.
local function gone()
  local t = os.date("*t")
  return (t.min * 60 + t.sec) / 3600
end

local function draw()
  local out = table.move(base, 1, W * H, 1, {})
  local n = #upper
  local down = floor(n * shown + 0.5)
  for k = down + 1, n do
    local i = upper[k].i
    out[i] = grain[i]
  end
  local surface = bottom
  for k = 1, down do
    local i = lower[k].i
    out[i] = grain[i]
    if i % W == cx % W then surface = min(surface, (i - 1) // W + 1) end
  end
  -- The falling grains.
  if down < n then
    for y = neck, surface - 1 do
      if (y - frame) % 3 ~= 0 then put(out, cx, y, sand[(y - frame) % 5 + 1]) end
    end
  end
  data = table.concat(out)
end

local function tick()
  frame = frame + 1
  local now = gone()
  -- A new hour (or the clock was set): the sand runs over in a few seconds.
  if abs(now - shown) > 0.02 then
    shown = shown + (now > shown and 1 or -1) * min(abs(now - shown), 0.03)
  else
    shown = now
  end
  draw()
end

local function run()
  jantar.timer(place == "desktop" and 0.5 or 0.12, function() tick(); run() end)
end

function p.view(where, _, board)
  if not board then return nil end
  if board.width ~= W or board.height ~= H then
    local first = not W
    W, H, place = board.width, board.height, where
    build()
    shown = gone()
    draw()
    if first then run() end
  end
  return { cells = { width = W, height = H, data = data, colors = colors } }
end

return p
