-- Memory in use (MemTotal - MemAvailable from /proc/meminfo), with a chart.
-- [plugins.memory] interval = 5          (seconds, 1-60)
--                  show = "percent"      ("percent" or "size": gigabytes)
--                  graph = false         (a small chart on the panel; a tile always has one)
local p = {}
local every, show, graph = 5, "percent", false
local used, total, swap = nil, nil, nil
local history = {}
-- The chart covers about 10 minutes, whatever the interval.
local keep = 120

local words = {
  pl = { mem = "RAM", of = "z", swap = "Swap" },
  en = { mem = "RAM", of = "of", swap = "Swap" },
  de = { mem = "RAM", of = "von", swap = "Swap" },
  es = { mem = "RAM", of = "de", swap = "Swap" },
  lt = { mem = "RAM", of = "iš", swap = "Swap" },
  lv = { mem = "RAM", of = "no", swap = "Swap" },
  et = { mem = "RAM", of = "/", swap = "Saaleala" },
  nb = { mem = "RAM", of = "av", swap = "Swap" },
  fr = { mem = "RAM", of = "sur", swap = "Swap" },
}
local w = words.en

-- kB values of /proc/meminfo by name.
local function meminfo()
  local text = jantar.read("/proc/meminfo")
  if not text then return nil end
  local v = {}
  for key, kb in text:gmatch("([%w_()]+):%s+(%d+)") do v[key] = tonumber(kb) end
  return v
end

local function gb(kb)
  return string.format("%.1f GB", kb / 1048576)
end

local function tick()
  local v = meminfo()
  if v and v.MemTotal and v.MemTotal > 0 then
    -- Kernels before 3.14 have no MemAvailable.
    local free = v.MemAvailable or ((v.MemFree or 0) + (v.Buffers or 0) + (v.Cached or 0))
    total = v.MemTotal
    used = math.max(total - free, 0)
    if v.SwapTotal and v.SwapTotal > 0 then
      swap = v.SwapTotal - (v.SwapFree or 0)
    else
      swap = nil
    end
    history[#history + 1] = used / total
    if #history > keep then table.remove(history, 1) end
  end
  jantar.timer(every, tick)
end

function p.init(cfg)
  every = math.min(math.max(tonumber(cfg.interval) or 5, 1), 60)
  show = cfg.show == "size" and "size" or "percent"
  graph = cfg.graph == true
  keep = math.max(math.floor(600 / every), 10)
  w = words[jantar.lang()] or words.en
  tick()
end

function p.view(place)
  if not used then return nil end
  local share = used / total
  local percent = string.format("%d%%", math.floor(100 * share + 0.5))
  local amount = gb(used) .. " " .. w.of .. " " .. gb(total)
  if place == "desktop" then
    local lines = { amount }
    if swap then lines[2] = w.swap .. ": " .. gb(swap) end
    return {
      text = show == "size" and gb(used) or percent,
      value = share,
      graph = history,
      lines = lines,
    }
  end
  local text = w.mem .. " " .. (show == "size" and gb(used) or percent)
  if graph then return { text = text, graph = history } end
  return { text = text, value = share }
end

return p
