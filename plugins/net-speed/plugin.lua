-- Download and upload speed, from the byte counters in /proc/net/dev.
-- The interface is the one with the default route (/proc/net/route); without one,
-- every interface but the loopback and virtual bridges is counted.
-- [plugins.net-speed] interval = 2      (seconds, 1-60)
--                     interface = ""    (e.g. "wlan0"; empty: the default route's)
--                     unit = "bytes"    ("bytes": MB/s, "bits": Mbit/s)
--                     graph = false     (a small chart on the panel; a tile always has one)
local p = {}
local every, unit, graph, chosen = 2, "bytes", false, ""
local last = nil     -- { rx, tx } of the previous reading
local now = nil      -- { down, up, rx, tx, name }: bytes per second and totals
local history = {}   -- download speeds, bytes per second
local keep = 120

-- Interfaces that only carry traffic already counted on a real one.
local VIRTUAL = { "^lo$", "^docker", "^veth", "^virbr", "^br%-", "^vnet", "^cni", "^flannel", "^cali", "^podman" }

local words = {
  pl = { received = "Pobrano", sent = "Wysłano", all = "wszystkie", byte = "B" },
  en = { received = "Received", sent = "Sent", all = "all", byte = "B" },
  de = { received = "Empfangen", sent = "Gesendet", all = "alle", byte = "B" },
  es = { received = "Recibido", sent = "Enviado", all = "todas", byte = "B" },
  lt = { received = "Gauta", sent = "Išsiųsta", all = "visos", byte = "B" },
  lv = { received = "Saņemts", sent = "Nosūtīts", all = "visas", byte = "B" },
  et = { received = "Vastu võetud", sent = "Saadetud", all = "kõik", byte = "B" },
  nb = { received = "Mottatt", sent = "Sendt", all = "alle", byte = "B" },
  fr = { received = "Reçu", sent = "Envoyé", all = "toutes", byte = "o" },
}
local w = words.en

local function virtual(name)
  for _, pattern in ipairs(VIRTUAL) do
    if name:match(pattern) then return true end
  end
  return false
end

-- The interface of the default route, or nil.
local function default_route()
  local text = jantar.read("/proc/net/route")
  if not text then return nil end
  for line in text:gmatch("[^\n]+") do
    local name, dest, flags = line:match("^(%S+)%s+(%x+)%s+%x+%s+(%x+)")
    -- Flags: 0x1 = up.
    if name and dest == "00000000" and (tonumber(flags, 16) or 0) % 2 == 1 then return name end
  end
end

-- Received and sent bytes of the interface (or of every real one), and its name.
local function counters()
  local text = jantar.read("/proc/net/dev")
  if not text then return nil end
  local want = chosen ~= "" and chosen or default_route()
  local rx, tx, found = 0, 0, false
  for line in text:gmatch("[^\n]+") do
    local name, rest = line:match("^%s*([^%s:]+):%s*(.*)$")
    if name then
      local f = {}
      for n in rest:gmatch("%d+") do f[#f + 1] = tonumber(n) end
      if #f >= 9 and ((want and name == want) or (not want and not virtual(name))) then
        rx, tx, found = rx + f[1], tx + f[9], true
      end
    end
  end
  if not found then return nil end
  return rx, tx, want or w.all
end

-- A speed in bytes per second, as "1.2 MB/s" or "9.6 Mbit/s".
local function speed(bytes)
  local v, units
  if unit == "bits" then
    v, units = bytes * 8, { "bit/s", "kbit/s", "Mbit/s", "Gbit/s" }
  else
    local b = w.byte
    v, units = bytes, { b .. "/s", "k" .. b .. "/s", "M" .. b .. "/s", "G" .. b .. "/s" }
  end
  local i = 1
  while v >= 1000 and i < #units do v, i = v / 1000, i + 1 end
  if i > 1 and v < 10 then return string.format("%.1f %s", v, units[i]) end
  return string.format("%d %s", math.floor(v + 0.5), units[i])
end

-- An amount of bytes, as "2.7 GB".
local function amount(bytes)
  local b = w.byte
  local units = { b, "k" .. b, "M" .. b, "G" .. b, "T" .. b }
  local v, i = bytes, 1
  while v >= 1000 and i < #units do v, i = v / 1000, i + 1 end
  if i > 1 and v < 10 then return string.format("%.1f %s", v, units[i]) end
  return string.format("%d %s", math.floor(v + 0.5), units[i])
end

local function tick()
  local rx, tx, name = counters()
  if rx then
    -- A new interface or a counter reset (driver reload): start over, no bogus spike.
    if last and last.name == name and rx >= last.rx and tx >= last.tx then
      now = { down = (rx - last.rx) / every, up = (tx - last.tx) / every, rx = rx, tx = tx, name = name }
      history[#history + 1] = now.down
      if #history > keep then table.remove(history, 1) end
    elseif last and last.name ~= name then
      now, history = nil, {}
    end
    last = { rx = rx, tx = tx, name = name }
  else
    last, now = nil, nil
  end
  jantar.timer(every, tick)
end

-- The chart, scaled to its own highest point (at least 10 kB/s, so idle stays flat).
local function chart()
  local top = 10000
  for _, v in ipairs(history) do top = math.max(top, v) end
  local out = {}
  for i, v in ipairs(history) do out[i] = v / top end
  return out
end

function p.init(cfg)
  every = math.min(math.max(tonumber(cfg.interval) or 2, 1), 60)
  unit = cfg.unit == "bits" and "bits" or "bytes"
  graph = cfg.graph == true
  chosen = tostring(cfg.interface or ""):match("^%s*(.-)%s*$")
  keep = math.min(math.max(math.floor(600 / every), 10), 120)
  w = words[jantar.lang()] or words.en
  tick()
end

function p.view(place)
  if not now then return nil end
  if place == "desktop" then
    return {
      title = now.name,
      text = "↓ " .. speed(now.down),
      icon = "network-transmit-receive",
      graph = chart(),
      lines = {
        "↑ " .. speed(now.up),
        w.received .. ": " .. amount(now.rx),
        w.sent .. ": " .. amount(now.tx),
      },
    }
  end
  local text = "↓ " .. speed(now.down) .. "  ↑ " .. speed(now.up)
  if graph then return { text = text, graph = chart() } end
  return { text = text }
end

return p
