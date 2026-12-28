-- Snow: flakes drift down in a changing wind and settle on the ground, on the digits of
-- the clock and on the screensaver's other panels. When the clock changes, the snow that
-- lay on it falls. Deep snow melts from below.
-- [plugins.snow] amount = 2   (1 light, 2 steady, 3 heavy)
local p = { rows = 108 }
local W, H, place
local amount = 2
local floor, random, sin, max, min = math.floor, math.random, math.sin, math.max, math.min
local flakes, snow, solid = {}, {}, {}
local loose, mask, time, lying = {}, nil, 0, 0
local colors = { a = "#ffffffe0", b = "#e8f1fbb4", c = "#cfe0f280", s = "#f6faffe6", t = "#e3edf9e6" }
local data

local function free(i)
  return i <= W * H and not snow[i] and not solid[i]
end

-- Everything that lies is looked at again: what it lay on may be gone.
local function shake()
  loose = {}
  for i = W * H, 1, -1 do
    if snow[i] then loose[#loose + 1] = i end
  end
end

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
  shake()
end

local function new_flake(y)
  local size = random(3)
  return { x = random() * W, y = y or 0, v = 0.3 + size * 0.2, p = random() * 6, c = size == 3 and "a" or size == 2 and "b" or "c" }
end

-- Depth of the snow under (and with) cell i, at most n.
local function depth(i, n)
  local d = 0
  while d < n and i <= W * H and snow[i] do d, i = d + 1, i + W end
  return d
end

-- A flake that touched something lies down there, or slides to a lower place beside it.
local function settle(i)
  local x = (i - 1) % W
  for _, side in ipairs(random(2) == 1 and { 1, -1 } or { -1, 1 }) do
    if x + side >= 0 and x + side < W and free(i + side) and free(i + side + W) then return i + side, true end
  end
  return i, false
end

local function lie(i)
  -- Not higher than a little on the panels, nor over them.
  if depth(i + W, 4) >= 4 and i < W * (H - H // 5) then return end
  if not snow[i] then
    snow[i] = random(5) == 1 and "t" or "s"
    lying = lying + 1
  end
end

local function step()
  time = time + 0.1
  local wind = sin(time * 0.13) * 0.35 + sin(time * 0.05 + 1) * 0.3
  -- Snow whose support is gone.
  if #loose > 0 then
    local still = {}
    for _, i in ipairs(loose) do
      if snow[i] and i + W <= W * H and free(i + W) then
        snow[i + W], snow[i] = snow[i], nil
        still[#still + 1] = i + W
      end
    end
    loose = still
  end
  for k, f in ipairs(flakes) do
    f.y = f.y + f.v
    f.x = (f.x + wind * f.v + sin(time * 1.3 + f.p) * 0.12) % W
    local x, y = floor(f.x) + 1, floor(f.y) + 1
    if y >= 1 then
      local i = (min(y, H) - 1) * W + min(x, W)
      if y > H then
        flakes[k] = new_flake()
      elseif not free(i) then
        flakes[k] = new_flake()
      elseif not free(i + W) then
        -- The small flakes pass in front of the panels: they are far or near.
        if f.c ~= "c" or i + W > W * H then
          local to, slid = settle(i)
          if slid then
            f.x, f.y = (to - 1) % W, (to - 1) // W
          else
            lie(i)
            flakes[k] = new_flake()
          end
        end
      end
    end
  end
  -- Deep snow melts: the whole ground sinks by a row now and then.
  if lying > W * H * 0.12 then
    for x = 1, W do
      local i = (H - 1) * W + x
      if snow[i] then
        snow[i] = nil
        lying = lying - 1
      end
    end
    shake()
  end
end

local function draw()
  local out = {}
  for i = 1, W * H do out[i] = snow[i] or "." end
  for _, f in ipairs(flakes) do
    local x, y = floor(f.x) + 1, floor(f.y) + 1
    if x >= 1 and x <= W and y >= 1 and y <= H then out[(y - 1) * W + x] = f.c end
  end
  data = table.concat(out)
end

local function build()
  flakes, snow, solid, loose, mask, time, lying = {}, {}, {}, {}, nil, random() * 100, 0
  for k = 1, floor(W * H / 200 * amount) do flakes[k] = new_flake(random() * H * 0.98) end
end

local function run()
  jantar.timer(place == "desktop" and 0.2 or 0.1, function() step(); draw(); run() end)
end

function p.init(cfg)
  amount = min(max(floor(tonumber(cfg.amount) or 2), 1), 3)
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
  read_mask(board.mask)
  return { cells = { width = W, height = H, data = data, colors = colors } }
end

return p
