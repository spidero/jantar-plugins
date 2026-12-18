-- Temperatures and fan speeds of every hwmon sensor (/sys/class/hwmon): coretemp, k10temp,
-- the chipset, NVMe disks, graphics cards, motherboard chips (nct6775, it87...).
-- A tile lists the hottest sensor of each chip and its spinning fans, or every sensor.
-- [plugins.sensors] sensor = ""   (part of a sensor's name for the panel; empty: the hottest)
--                   all = false   (every sensor on the tile)
--                   unit = "c"    ("c" or "f")
--                   warn = 85     (°C: above it the widget is faded, with "!")
--                   interval = 5  (seconds, 1-60)
local p = {}
local every, wanted, all, unit, warn = 5, "", false, "c", 85
local sensors = nil -- { { name, kind = "temp"|"fan", value (°C or RPM), chip, main } }

local function read(path)
  local s = jantar.read(path)
  return s and s:match("^%s*(.-)%s*$")
end

-- hwmon2 before hwmon10.
local function by_number(a, b)
  local x, y = tonumber(a:match("%d+")) or 0, tonumber(b:match("%d+")) or 0
  if x ~= y then return x < y end
  return a < b
end

local function scan()
  local list, used = {}, {}
  local chips = jantar.list("/sys/class/hwmon") or {}
  table.sort(chips, by_number)
  for chip_index, chip in ipairs(chips) do
    local dir = "/sys/class/hwmon/" .. chip .. "/"
    local driver = read(dir .. "name") or chip
    local files = jantar.list(dir:sub(1, -2)) or {}
    table.sort(files, by_number)
    local hottest = nil
    for _, f in ipairs(files) do
      local kind, id = f:match("^(%a+)(%d+)_input$")
      if kind == "temp" or kind == "fan" then
        local raw = tonumber(read(dir .. f) or "")
        local value = raw and (kind == "temp" and raw / 1000 or raw)
        -- Sensors that are not wired report -128, 127 or 255 °C.
        if value and (kind == "fan" or (value > -40 and value < 125)) then
          local label = read(dir .. kind .. id .. "_label") or (kind .. id)
          local name = label == driver and driver or (driver .. " " .. label)
          if used[name] then
            used[name] = used[name] + 1
            name = name .. " " .. used[name]
          else
            used[name] = 1
          end
          local s = { name = name, kind = kind, value = value, chip = chip_index }
          list[#list + 1] = s
          if kind == "temp" and (not hottest or value > hottest.value) then hottest = s end
          if kind == "fan" and value > 0 then s.main = true end
        end
      end
    end
    if hottest then hottest.main = true end
  end
  return list
end

local function tick()
  local list = scan()
  sensors = #list > 0 and list or nil
  jantar.timer(every, tick)
end

local function shown(s)
  if s.kind == "fan" then return string.format("%d RPM", math.floor(s.value + 0.5)) end
  if unit == "f" then return string.format("%d°F", math.floor(s.value * 9 / 5 + 32 + 0.5)) end
  return string.format("%d°C", math.floor(s.value + 0.5))
end

-- The sensor for the panel: the chosen one, else the hottest.
local function headline()
  if wanted ~= "" then
    local needle = wanted:lower()
    for _, s in ipairs(sensors) do
      if s.name:lower():find(needle, 1, true) then return s end
    end
  end
  local best = nil
  for _, s in ipairs(sensors) do
    if s.kind == "temp" and (not best or s.value > best.value) then best = s end
  end
  return best or sensors[1]
end

local function hot(s)
  return s.kind == "temp" and s.value > warn
end

function p.init(cfg)
  every = math.min(math.max(tonumber(cfg.interval) or 5, 1), 60)
  wanted = tostring(cfg.sensor or ""):match("^%s*(.-)%s*$")
  all = cfg.all == true
  unit = cfg.unit == "f" and "f" or "c"
  warn = tonumber(cfg.warn) or 85
  tick()
end

function p.view(place)
  if not sensors then return nil end
  local top = headline()
  local any_hot = false
  for _, s in ipairs(sensors) do any_hot = any_hot or hot(s) end
  local icon = top.kind == "fan" and "fan" or "temperature"
  if place == "desktop" then
    local lines = {}
    for _, s in ipairs(sensors) do
      if #lines == 8 then break end
      if all or s.main then lines[#lines + 1] = s.name .. "  " .. shown(s) .. (hot(s) and " !" or "") end
    end
    return { text = shown(top) .. (any_hot and " !" or ""), icon = icon, dim = any_hot, lines = lines }
  end
  return { text = shown(top) .. (any_hot and " !" or ""), icon = icon, dim = any_hot }
end

return p
