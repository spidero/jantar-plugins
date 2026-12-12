-- The processor's temperature, from hwmon (coretemp, k10temp, zenpower, cpu_thermal...)
-- or, without one, from a thermal zone (x86_pkg_temp, cpu-thermal...).
-- [plugins.cpu-temp] interval = 5   (seconds, 1-60)
--                    unit = "c"     ("c" or "f")
--                    warn = 85      (°C: above it the widget is faded, with "!")
--                    graph = false  (a small chart on the panel; a tile always has one)
local p = {}
local every, unit, warn, graph = 5, "c", 85, false
local sensor = nil -- { path = ".../temp1_input", name = "k10temp Tctl" }
local now, top = nil, nil -- °C
local history = {}
local keep = 120

-- hwmon drivers of processors, best first.
local HWMON = { "coretemp", "k10temp", "zenpower", "cpu_thermal", "cpu-thermal", "soc_thermal", "soc-thermal" }
-- Inputs of one driver, best first: the whole package, then the die.
local LABELS = { "Package id 0", "Tdie", "Tctl" }
-- Thermal zone types, best first.
local ZONES = { "x86_pkg_temp", "cpu-thermal", "cpu_thermal", "soc-thermal", "soc_thermal", "cpu", "acpitz" }

local words = {
  pl = { cpu = "CPU", max = "Najwyżej" },
  en = { cpu = "CPU", max = "Highest" },
  de = { cpu = "CPU", max = "Höchstwert" },
  es = { cpu = "CPU", max = "Máxima" },
  lt = { cpu = "CPU", max = "Daugiausia" },
  lv = { cpu = "CPU", max = "Augstākā" },
  et = { cpu = "CPU", max = "Kõrgeim" },
  nb = { cpu = "CPU", max = "Høyeste" },
  fr = { cpu = "CPU", max = "Maximum" },
}
local w = words.en

local function read(path)
  local s = jantar.read(path)
  return s and s:match("^%s*(.-)%s*$")
end

local function rank(list, value)
  for i, v in ipairs(list) do
    if v == value then return i end
  end
end

-- The best temperature input of one hwmon directory.
local function hwmon_input(dir, driver)
  local names = jantar.list(dir:sub(1, -2)) or {}
  local best, best_rank = nil, math.huge
  for _, n in ipairs(names) do
    local id = n:match("^(temp%d+)_input$")
    if id then
      local label = read(dir .. id .. "_label")
      local r = (label and rank(LABELS, label)) or (#LABELS + tonumber(id:match("%d+")))
      if r < best_rank then
        best, best_rank = { path = dir .. n, name = driver .. (label and " " .. label or "") }, r
      end
    end
  end
  return best
end

local function find()
  local best, best_rank = nil, math.huge
  for _, h in ipairs(jantar.list("/sys/class/hwmon") or {}) do
    local dir = "/sys/class/hwmon/" .. h .. "/"
    local driver = read(dir .. "name")
    local r = driver and rank(HWMON, driver)
    if r and r < best_rank then
      local input = hwmon_input(dir, driver)
      if input then best, best_rank = input, r end
    end
  end
  if best then return best end
  for _, z in ipairs(jantar.list("/sys/class/thermal") or {}) do
    if z:match("^thermal_zone%d+$") then
      local dir = "/sys/class/thermal/" .. z .. "/"
      local kind = read(dir .. "type")
      local r = kind and rank(ZONES, kind)
      if r and r < best_rank then
        best, best_rank = { path = dir .. "temp", name = kind }, r
      end
    end
  end
  return best
end

local function degrees(c)
  if unit == "f" then return string.format("%d°F", math.floor(c * 9 / 5 + 32 + 0.5)) end
  return string.format("%d°C", math.floor(c + 0.5))
end

-- 20 °C .. 100 °C as 0..1 for the bar and the chart.
local function level(c)
  return math.min(math.max((c - 20) / 80, 0), 1)
end

local function tick()
  sensor = sensor or find()
  local milli = sensor and tonumber(read(sensor.path) or "")
  if milli then
    now = milli / 1000
    top = math.max(top or now, now)
    history[#history + 1] = level(now)
    if #history > keep then table.remove(history, 1) end
  else
    -- The sensor went away (a driver reloaded, hwmon renumbered): look again next time.
    sensor, now = nil, nil
  end
  jantar.timer(every, tick)
end

function p.init(cfg)
  every = math.min(math.max(tonumber(cfg.interval) or 5, 1), 60)
  unit = cfg.unit == "f" and "f" or "c"
  warn = tonumber(cfg.warn) or 85
  graph = cfg.graph == true
  keep = math.max(math.floor(600 / every), 10)
  w = words[jantar.lang()] or words.en
  tick()
end

function p.view(place)
  if not now then return nil end
  local hot = now > warn
  local text = degrees(now) .. (hot and " !" or "")
  if place == "desktop" then
    return {
      text = text,
      value = level(now),
      graph = history,
      dim = hot,
      lines = { sensor.name, w.max .. ": " .. degrees(top) },
    }
  end
  text = w.cpu .. " " .. text
  if graph then return { text = text, graph = history, dim = hot } end
  return { text = text, dim = hot }
end

return p
