-- Batteries of wireless mice, keyboards, headsets and controllers. Three sources, merged:
--   /sys/class/power_supply entries with scope "Device" (hidpp_battery_* of Logitech,
--     hid-*-battery of Bluetooth HID devices, game controllers);
--   `upower -d` peripherals (adds Bluetooth headsets that BlueZ reports);
--   optionally `headsetcontrol` (headsets with a USB receiver).
-- Hidden when there is no such device.
-- [plugins.devices] interval = 60          (seconds)
--                   low = 15               (percent: below it faded, with "!")
--                   headsetcontrol = false
local p = {}
local every, low, ask_headset = 60, 15, false
local sys, up, headsets = {}, {}, {}
local upower = true -- false once upower turned out to be missing

-- Charge of devices that report only a level.
local LEVELS = { full = 100, high = 80, normal = 55, low = 20, critical = 5 }

local ICONS = {
  mouse = "input-mouse", keyboard = "input-keyboard", headset = "audio-headset",
  headphones = "audio-headphones", ["gaming-input"] = "input-gaming", tablet = "input-tablet",
  touchpad = "input-touchpad", phone = "phone", speaker = "audio-speakers",
}

local words = {
  pl = { headset = "Słuchawki", none = "Brak urządzeń bezprzewodowych z baterią" },
  en = { headset = "Headset", none = "No wireless devices with a battery" },
  de = { headset = "Headset", none = "Keine kabellosen Geräte mit Akku" },
  es = { headset = "Auriculares", none = "No hay dispositivos inalámbricos con batería" },
  lt = { headset = "Ausinės", none = "Nėra belaidžių įrenginių su baterija" },
  lv = { headset = "Austiņas", none = "Nav bezvadu ierīču ar akumulatoru" },
  et = { headset = "Peakomplekt", none = "Akuga juhtmeta seadmeid pole" },
  nb = { headset = "Hodesett", none = "Ingen trådløse enheter med batteri" },
  fr = { headset = "Casque", none = "Aucun appareil sans fil avec batterie" },
}

local function read(path)
  local s = jantar.read(path)
  return s and s:match("^%s*(.-)%s*$")
end

-- The kind of a device from its name, when nothing else tells it.
local function guess(name)
  local n = name:lower()
  if n:find("mouse") or n:find("mx master") or n:find("mx anywhere") or n:find("trackball") then
    return "mouse"
  elseif n:find("keyboard") or n:find("keys") then
    return "keyboard"
  elseif n:find("headset") or n:find("headphone") or n:find("arctis") or n:find("buds") then
    return "headset"
  elseif n:find("controller") or n:find("gamepad") then
    return "gaming-input"
  end
end

local function scan_sys()
  local found = {}
  for _, entry in ipairs(jantar.list("/sys/class/power_supply") or {}) do
    local dir = "/sys/class/power_supply/" .. entry .. "/"
    if read(dir .. "scope") == "Device" then
      local level = tonumber(read(dir .. "capacity") or "")
      level = level or LEVELS[(read(dir .. "capacity_level") or ""):lower()]
      if level then
        local name = read(dir .. "model_name")
        if not name or name == "" then name = entry end
        local status = read(dir .. "status") or ""
        found[#found + 1] = {
          id = entry, name = name, level = level, kind = guess(name),
          charging = status == "Charging" or status == "Full",
        }
      end
    end
  end
  return found
end

-- Peripherals in `upower -d`: blocks that are not a power supply, not the DisplayDevice.
local function parse_upower(out)
  local found = {}
  for block in (out .. "\n"):gmatch("Device: (.-)\n\n") do
    local path = block:match("^(%S+)") or ""
    local supply = block:match("\n%s*power supply:%s*(%a+)")
    local kind = block:match("\n  (%S+)%s*\n")
    if supply == "no" and not path:find("DisplayDevice") and kind ~= "line-power" and kind ~= "unknown" then
      local level = tonumber(block:match("\n%s*percentage:%s*([%d.]+)%%") or "")
      local named = LEVELS[block:match("\n%s*battery%-level:%s*(%a+)") or ""]
      if named and (not level or level == 0) then level = named end
      if level then
        local state = block:match("\n%s*state:%s*(%S+)") or ""
        found[#found + 1] = {
          id = block:match("\n%s*native%-path:%s*(%S+)") or path,
          name = block:match("\n%s*model:%s*([^\n]-)%s*\n") or kind,
          level = math.floor(level + 0.5),
          kind = kind,
          charging = state == "charging" or state == "fully-charged",
        }
      end
    end
  end
  return found
end

-- headsetcontrol 3 (`-o json`); 2.x printed just a number with -c (-1 charging, -2 off).
local function parse_headsetcontrol(out)
  local found = {}
  local data = out:match("^%s*{") and jantar.json(out)
  if data then
    for _, d in ipairs(data.devices or {}) do
      local b = d.battery or {}
      local status = tostring(b.status or "")
      local level = tonumber(b.level)
      if level and level >= 0 and status ~= "BATTERY_UNAVAILABLE" then
        local name = d.product or d.device
        found[#found + 1] = {
          id = "headsetcontrol:" .. #found, name = name, level = level, kind = "headset",
          charging = status == "BATTERY_CHARGING",
        }
      end
    end
  else
    local n = tonumber(out:match("^%s*(-?%d+)") or "")
    if n and n >= 0 then
      found[1] = { id = "headsetcontrol:0", level = n, kind = "headset", charging = false }
    end
  end
  return found
end

local function tick()
  sys = scan_sys()
  if upower then
    jantar.run("upower -d 2>/dev/null", function(out, code)
      if code == 127 then upower = false end
      up = code == 0 and parse_upower(out or "") or {}
    end)
  end
  if ask_headset then
    jantar.run("headsetcontrol -b -o json 2>/dev/null || headsetcontrol -c -b 2>/dev/null", function(out, code)
      headsets = code == 0 and parse_headsetcontrol(out or "") or {}
    end)
  end
  jantar.timer(every, tick)
end

-- All devices, each once (upower repeats what sysfs has), lowest charge first.
local function devices()
  local all, seen = {}, {}
  for _, list in ipairs({ sys, up, headsets }) do
    for _, d in ipairs(list) do
      if not seen[d.id] then
        seen[d.id] = true
        all[#all + 1] = d
      end
    end
  end
  table.sort(all, function(a, b)
    if a.level ~= b.level then return a.level < b.level end
    return (a.name or "") < (b.name or "")
  end)
  return all
end

local function percent(d)
  return string.format("%d%%%s", d.level, d.charging and " +" or "")
end

function p.init(cfg)
  every = math.min(math.max(tonumber(cfg.interval) or 60, 10), 600)
  low = tonumber(cfg.low) or 15
  ask_headset = cfg.headsetcontrol == true
  tick()
end

function p.view(place)
  local all = devices()
  local first = all[1]
  local w = words[jantar.lang()] or words.en
  if not first then
    if place == "desktop" then return { text = "–", icon = "battery", dim = true, lines = { w.none } } end
    return nil
  end
  local warn = first.level <= low and not first.charging
  local icon = ICONS[first.kind or ""] or "battery"
  local text = percent(first) .. (warn and " !" or "")
  if place == "desktop" then
    local lines = {}
    for i, d in ipairs(all) do
      if i > 6 then break end
      local name = d.name or w.headset
      -- Long model names ("K380 Multi-Device Keyboard") cut to fit a tile.
      if utf8.len(name) and utf8.len(name) > 22 then
        name = name:sub(1, utf8.offset(name, 22) - 1):gsub("%s+$", "") .. "…"
      end
      lines[i] = name .. ": " .. percent(d)
    end
    return { text = text, icon = icon, value = first.level / 100, dim = warn, lines = lines }
  end
  return { text = text, icon = icon, dim = warn }
end

return p
