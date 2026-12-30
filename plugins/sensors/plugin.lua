-- Temperatures and fan speeds of every hwmon sensor (/sys/class/hwmon): coretemp, k10temp,
-- the chipset, NVMe disks, graphics cards, motherboard chips (nct6775, it87...).
-- A tile lists the hottest sensor of each chip and its spinning fans, or every sensor:
-- the processor first, then the graphics card, disks, other chips, the motherboard, fans.
-- Motherboard chips report inputs that are not wired (0, 113, 127 °C...): left out.
-- [plugins.sensors] sensor = ""   (part of a sensor's name for the panel; empty: the
--                                  processor, else the hottest)
--                   all = false   (every sensor on the tile)
--                   unit = "c"    ("c" or "f")
--                   warn = 85     (°C: above it the widget is faded, with "!")
--                   interval = 5  (seconds, 1-60)
local p = {}
local every, wanted, all, unit, warn = 5, "", false, "c", 85
local none = {
  en = "No sensors found", pl = "Nie znaleziono czujników", de = "Keine Sensoren gefunden",
  es = "No se encontraron sensores", lt = "Jutiklių nerasta", lv = "Sensori nav atrasti",
  et = "Andureid ei leitud", nb = "Fant ingen sensorer", fr = "Aucun capteur trouvé",
}
local sensors = nil -- { { name, kind = "temp"|"fan", value (°C or RPM), rank, main } }

-- Where a chip's sensors go on the tile, by its driver: lower first.
local function rank(driver)
  if driver == "k10temp" or driver == "coretemp" or driver == "zenpower" or driver == "cpu_thermal" then
    return 1
  end
  if driver == "amdgpu" or driver == "radeon" or driver == "nouveau" or driver == "i915" or driver == "xe" then
    return 2
  end
  if driver == "nvme" or driver == "drivetemp" then return 3 end
  if driver:match("^nct%d") or driver:match("^it8%d") or driver:match("^w83") or driver:match("^f71") then
    return 5
  end
  return 4
end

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

-- A motherboard chip's temperature that is not wired: 0 or 100 °C and more, or an
-- AUXTIN/SYSTIN input with no limit set (lm-sensors leaves these out too).
local function unwired(dir, id, label, value)
  if value <= 0 or value >= 100 then return true end
  if label:match("^AUXTIN") or label:match("^SYSTIN") then
    return (tonumber(read(dir .. "temp" .. id .. "_max") or "") or 0) <= 0
  end
  return false
end

local function scan()
  local list, used = {}, {}
  local chips = jantar.list("/sys/class/hwmon") or {}
  table.sort(chips, by_number)
  for _, chip in ipairs(chips) do
    local dir = "/sys/class/hwmon/" .. chip .. "/"
    local driver = read(dir .. "name") or chip
    local order = rank(driver)
    local files = jantar.list(dir:sub(1, -2)) or {}
    table.sort(files, by_number)
    local hottest = nil
    for _, f in ipairs(files) do
      local kind, id = f:match("^(%a+)(%d+)_input$")
      if kind == "temp" or kind == "fan" then
        local raw = tonumber(read(dir .. f) or "")
        local value = raw and (kind == "temp" and raw / 1000 or raw)
        -- Sensors that are not wired report -128, 127 or 255 °C.
        local label = read(dir .. kind .. id .. "_label") or (kind .. id)
        if value and kind == "temp" and (value <= -40 or value >= 125 or (order == 5 and unwired(dir, id, label, value))) then
          value = nil
        end
        if value then
          local name = label == driver and driver or (driver .. " " .. label)
          if used[name] then
            used[name] = used[name] + 1
            name = name .. " " .. used[name]
          else
            used[name] = 1
          end
          local s = { name = name, kind = kind, value = value, rank = order, n = #list }
          list[#list + 1] = s
          if kind == "temp" and (not hottest or value > hottest.value) then hottest = s end
          if kind == "fan" and value > 0 then s.main = true end
        end
      end
    end
    if hottest then hottest.main = true end
  end
  -- Temperatures by chip kind, then fans; hwmon order within each.
  table.sort(list, function(a, b)
    local x, y = a.kind == "fan" and 9 or a.rank, b.kind == "fan" and 9 or b.rank
    if x ~= y then return x < y end
    return a.n < b.n
  end)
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

-- The sensor for the panel: the chosen one, else the processor, else the hottest.
local function headline()
  if wanted ~= "" then
    local needle = wanted:lower()
    for _, s in ipairs(sensors) do
      if s.name:lower():find(needle, 1, true) then return s end
    end
  end
  local best = nil
  for _, s in ipairs(sensors) do
    if s.kind == "temp" and s.rank == 1 and s.main then return s end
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
  if not sensors then
    -- A virtual machine, for example: the tile says so, the panel stays without it.
    if place ~= "desktop" then return nil end
    return { text = "–", icon = "temperature-normal", dim = true, lines = { none[jantar.lang()] or none.en } }
  end
  local top = headline()
  local any_hot = false
  for _, s in ipairs(sensors) do any_hot = any_hot or hot(s) end
  -- Names icon themes have (Breeze): none has "temperature" or "fan".
  local icon = top.kind == "fan" and "speedometer" or "temperature-normal"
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
