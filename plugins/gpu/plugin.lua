-- The graphics card's load, memory and temperature:
--   AMD (amdgpu)       gpu_busy_percent, mem_info_vram_*, hwmon temp1_input, in sysfs
--   NVIDIA (its driver) nvidia-smi --query-gpu=...
--   Intel (i915, xe)   no load in sysfs: the clock against its highest, as a rough level
-- A card that is asleep (runtime_status "suspended", e.g. the NVIDIA card of a laptop) is
-- not woken up: the widget shows it is off and asks again later.
-- [plugins.gpu] interval = 2   (seconds, 1-60)
--               card = ""      (e.g. "card1"; empty: the first that reports its load)
--               graph = false  (a small chart on the panel; a tile always has one)
local p = {}
local every, chosen, graph = 2, "", false
local cards = nil  -- candidates, best first: { dir, kind = "amd"|"nvidia"|"intel"|"xe" }
local card = nil   -- the one in use
local now = nil    -- { load (0..1), mhz, max_mhz, used, total (bytes), temp (°C), name, off }
local history = {}
local keep = 120
local generation = 0

local SMI = "nvidia-smi --query-gpu=name,utilization.gpu,memory.used,memory.total,temperature.gpu"
  .. " --format=csv,noheader,nounits 2>/dev/null"

local words = {
  pl = { memory = "Pamięć", of = "z", temp = "Temperatura", clock = "Taktowanie", off = "Uśpiona" },
  en = { memory = "Memory", of = "of", temp = "Temperature", clock = "Clock", off = "Asleep" },
  de = { memory = "Speicher", of = "von", temp = "Temperatur", clock = "Takt", off = "Im Ruhezustand" },
  es = { memory = "Memoria", of = "de", temp = "Temperatura", clock = "Frecuencia", off = "En reposo" },
  lt = { memory = "Atmintis", of = "iš", temp = "Temperatūra", clock = "Dažnis", off = "Užmigdyta" },
  lv = { memory = "Atmiņa", of = "no", temp = "Temperatūra", clock = "Frekvence", off = "Iemidzināta" },
  et = { memory = "Mälu", of = "/", temp = "Temperatuur", clock = "Sagedus", off = "Unes" },
  nb = { memory = "Minne", of = "av", temp = "Temperatur", clock = "Klokke", off = "Sover" },
  fr = { memory = "Mémoire", of = "sur", temp = "Température", clock = "Fréquence", off = "En veille" },
}
local w = words.en

local function read(path)
  local s = jantar.read(path)
  return s and s:match("^%s*(.-)%s*$")
end

local function number(path)
  return tonumber(read(path) or "")
end

local RANK = { amd = 1, nvidia = 2, xe = 3, intel = 3 }
local VENDOR = { amd = "AMD", nvidia = "NVIDIA", xe = "Intel", intel = "Intel" }

local function find()
  local list = {}
  for _, name in ipairs(jantar.list("/sys/class/drm") or {}) do
    if name:match("^card%d+$") and (chosen == "" or name == chosen) then
      local dir = "/sys/class/drm/" .. name .. "/"
      local vendor = read(dir .. "device/vendor")
      local kind
      if vendor == "0x1002" and read(dir .. "device/gpu_busy_percent") then
        kind = "amd"
      elseif vendor == "0x10de" then
        kind = "nvidia"
      elseif vendor == "0x8086" and read(dir .. "gt_act_freq_mhz") then
        kind = "intel"
      elseif vendor == "0x8086" and read(dir .. "device/tile0/gt0/freq0/act_freq") then
        kind = "xe"
      end
      if kind then list[#list + 1] = { dir = dir, kind = kind, name = name } end
    end
  end
  table.sort(list, function(a, b)
    if RANK[a.kind] ~= RANK[b.kind] then return RANK[a.kind] < RANK[b.kind] end
    return a.name < b.name
  end)
  return list
end

local function remember(reading)
  now = reading
  history[#history + 1] = reading.off and 0 or (reading.load or 0)
  if #history > keep then table.remove(history, 1) end
end

local function amd(dir)
  local temp
  local hw = jantar.list(dir .. "device/hwmon")
  if hw and hw[1] then
    local milli = number(dir .. "device/hwmon/" .. hw[1] .. "/temp1_input")
    temp = milli and milli / 1000
  end
  local busy = number(dir .. "device/gpu_busy_percent")
  if not busy then return nil end
  return {
    name = "AMD",
    load = busy / 100,
    used = number(dir .. "device/mem_info_vram_used"),
    total = number(dir .. "device/mem_info_vram_total"),
    temp = temp,
  }
end

local function intel(dir, kind)
  local act, top
  if kind == "xe" then
    act = number(dir .. "device/tile0/gt0/freq0/act_freq")
    top = number(dir .. "device/tile0/gt0/freq0/rp0_freq")
  else
    act = number(dir .. "gt_act_freq_mhz")
    top = number(dir .. "gt_RP0_freq_mhz") or number(dir .. "gt_max_freq_mhz")
  end
  if not act then return nil end
  return { name = "Intel", mhz = act, max_mhz = top, load = top and top > 0 and math.min(act / top, 1) or nil }
end

local tick

local function next_card()
  -- This card gave nothing (e.g. nouveau instead of NVIDIA's driver): try the next one.
  table.remove(cards, 1)
  card = cards[1]
end

local function schedule()
  local mine = generation
  jantar.timer(every, function()
    if mine == generation then tick() end
  end)
end

function tick()
  generation = generation + 1
  local mine = generation
  cards = cards or find()
  card = card or cards[1]
  if not card then
    now = nil
    return
  end
  if read(card.dir .. "device/power/runtime_status") == "suspended" then
    remember({ name = now and now.name or VENDOR[card.kind], off = true })
    return schedule()
  end
  if card.kind == "nvidia" then
    jantar.run(SMI, function(out, code)
      if mine ~= generation then return end
      local name, util, used, total, temp =
        (out or ""):match("^%s*([^,\n]+),%s*(%d+),%s*(%d+),%s*(%d+),%s*(%d+)")
      if code ~= 0 or not name then
        next_card()
        return tick()
      end
      local mib = 1048576
      remember({
        name = name, load = tonumber(util) / 100,
        used = tonumber(used) * mib, total = tonumber(total) * mib, temp = tonumber(temp),
      })
      schedule()
    end)
    return
  end
  local reading = card.kind == "amd" and amd(card.dir) or intel(card.dir, card.kind)
  if not reading then
    next_card()
    return tick()
  end
  remember(reading)
  schedule()
end

local function gb(bytes)
  return string.format("%.1f GB", bytes / 1073741824)
end

local function main_text()
  if now.off then return w.off end
  if card and (card.kind == "intel" or card.kind == "xe") then return string.format("%d MHz", now.mhz) end
  return string.format("%d%%", math.floor(100 * now.load + 0.5))
end

function p.init(cfg)
  every = math.min(math.max(tonumber(cfg.interval) or 2, 1), 60)
  chosen = tostring(cfg.card or ""):match("^%s*(.-)%s*$")
  graph = cfg.graph == true
  keep = math.min(math.max(math.floor(600 / every), 10), 120)
  w = words[jantar.lang()] or words.en
  tick()
end

function p.view(place)
  if not now then return nil end
  local text = main_text()
  if place == "desktop" then
    local lines = {}
    if now.used and now.total and now.total > 0 then
      lines[#lines + 1] = w.memory .. ": " .. gb(now.used) .. " " .. w.of .. " " .. gb(now.total)
    end
    if now.temp then lines[#lines + 1] = string.format("%s: %d°C", w.temp, math.floor(now.temp + 0.5)) end
    if now.mhz and now.max_mhz then
      lines[#lines + 1] = string.format("%s: %d %s %d MHz", w.clock, now.mhz, w.of, now.max_mhz)
    end
    return { title = now.name, text = text, value = now.load, dim = now.off, graph = history, lines = lines }
  end
  text = "GPU " .. text
  if graph then return { text = text, graph = history, dim = now.off } end
  return { text = text, value = now.load, dim = now.off }
end

return p
