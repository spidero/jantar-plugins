-- Falling sand. Streams of amber grains pour from above, slide down each other's slopes
-- and pile up into dunes, also on the clock and the other panels of the screensaver. When
-- there is enough of it, the bottom opens, the sand runs out and it starts again.
local p = { rows = 100 }
local W, H, place
local grid, solid = {}, {}      -- grid: a grain's color or false; solid: a panel's cell
local moving, spouts = {}, {}
local mask, settled, draining, ticks = nil, 0, false, 0
local floor, random = math.floor, math.random
local shades = { "a", "b", "c", "d", "e" }
local colors = {
  a = "#f2b25ce6", b = "#e09a45e6", c = "#ffd58ae6", d = "#c4752fe6", e = "#ffe9c4e6",
}
local data

local function new_spouts()
  spouts = {}
  for i = 1, place == "desktop" and 1 or 3 do
    spouts[i] = { x = random(floor(W * 0.05), floor(W * 0.95)) + 0.0, v = (random() - 0.5) * 0.5 }
  end
end

local function reset()
  grid, moving, settled, draining, ticks = {}, {}, 0, false, 0
  for i = 1, W * H do grid[i] = false end
  new_spouts()
end

-- The cells the panels cover are ground. Another picture there (the clock's next minute)
-- lets the grains that lay on it fall.
local function read_mask(new)
  if new == mask then return end
  mask, solid = new, {}
  if new and #new == W * H then
    local at = new:find("1", 1, true)
    while at do
      solid[at] = true
      at = new:find("1", at + 1, true)
    end
  end
  moving, settled = {}, 0
  for i = W * H, 1, -1 do
    if grid[i] then moving[#moving + 1] = i end
  end
end

-- Free for a grain: when the sand runs out it falls past the panels too.
local function free(i)
  return not grid[i] and (draining or not solid[i])
end

-- One step of one grain: its new cell, or nil when it lies still, or 0 when it is gone.
local function fall(i)
  local below = i + W
  if below > W * H then
    if draining then return 0 end
    return nil
  end
  if free(below) then return below end
  local x = (i - 1) % W
  local side = random(2) == 1 and 1 or -1
  for _ = 1, 2 do
    if x + side >= 0 and x + side < W then
      local j = below + side
      if free(j) and free(i + side) then return j end
    end
    side = -side
  end
  return nil
end

local function step()
  local still = {}
  for _, i in ipairs(moving) do
    local c = grid[i]
    if c then
      local j = fall(i)
      if j == nil then
        settled = settled + 1
        if draining then still[#still + 1] = i end
      else
        grid[i] = false
        if j > 0 then
          grid[j] = c
          still[#still + 1] = j
        end
      end
    end
  end
  moving = still
end

local function pour()
  ticks = ticks + 1
  -- The color changes slowly: layers in the dunes.
  local shade = shades[(ticks // 160) % #shades + 1]
  for _, s in ipairs(spouts) do
    s.x = s.x + s.v
    if s.x < 2 or s.x > W - 1 then s.v = -s.v; s.x = math.min(math.max(s.x, 2), W - 1) end
    if random(200) == 1 then s.v = (random() - 0.5) * 0.5 end
    for _ = 1, 2 do
      local i = floor(s.x) + random(-1, 1)
      if i >= 1 and i <= W and not grid[i] and not solid[i] then
        grid[i] = random(6) == 1 and shades[random(#shades)] or shade
        moving[#moving + 1] = i
      end
    end
  end
end

local function draw()
  local out = {}
  for i = 1, W * H do out[i] = grid[i] or "." end
  data = table.concat(out)
end

-- The bottom opens: every grain moves again, the lowest first.
local function drain()
  draining, moving = true, {}
  for i = W * H, 1, -1 do
    if grid[i] then moving[#moving + 1] = i end
  end
end

local function tick()
  if draining then
    step()
    step()
    if #moving == 0 then reset() end
  else
    pour()
    step()
    step()
    if settled > W * H * 0.42 then
      drain()
    end
  end
  draw()
end

local function run()
  jantar.timer(place == "desktop" and 0.2 or 0.07, function() tick(); run() end)
end

function p.view(where, _, board)
  if not board then return nil end
  if board.width ~= W or board.height ~= H then
    local first = not W
    W, H, place, mask = board.width, board.height, where, nil
    reset()
    draw()
    if first then run() end
  end
  read_mask(board.mask)
  return { cells = { width = W, height = H, data = data, colors = colors } }
end

return p
