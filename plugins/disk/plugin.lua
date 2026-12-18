-- How full the disks are, from `df -Pk` (coreutils and BusyBox both have it).
-- Without a list, every real disk is shown: a device path (/dev/..., a ZFS dataset,
-- server:/share), without loop devices (snaps), /boot and the system's own mounts;
-- mounts of the same file system (bind mounts, btrfs subvolumes, encrypted homes) once.
-- A left click refreshes.
-- [plugins.disk] mounts = ""     (e.g. "/, /home"; the first on the panel; empty: all)
--                warn = 90       (percent full: above it the widget is faded, with "!")
--                interval = 60   (seconds, 10-3600)
local p = {}
local every, warn, wanted = 60, 90, {}
local disks = nil -- { { mount, total, used, free } } in kB, in order
local generation = 0

local SKIP = { "^/boot", "^/snap/", "^/var/snap/", "^/var/lib/snapd/", "^/run/credentials/", "^/proc", "^/sys" }

local words = {
  pl = { free = "wolne" },
  en = { free = "free" },
  de = { free = "frei" },
  es = { free = "libre" },
  lt = { free = "laisva" },
  lv = { free = "brīvs" },
  et = { free = "vaba" },
  nb = { free = "ledig" },
  fr = { free = "libre" },
}
local w = words.en

local function skipped(mount)
  for _, pattern in ipairs(SKIP) do
    if mount:match(pattern) then return true end
  end
  return false
end

local function parse(out)
  local all, by_mount = {}, {}
  for line in out:gmatch("[^\n]+") do
    local dev, total, used, free, mount = line:match("^(%S+)%s+(%d+)%s+(%d+)%s+(%d+)%s+%d+%%%s+(.-)%s*$")
    total = tonumber(total)
    if dev and total and total > 0 then
      local d = { dev = dev, mount = mount, total = total, used = tonumber(used), free = tonumber(free) }
      all[#all + 1] = d
      by_mount[mount] = d
    end
  end
  local list = {}
  if #wanted > 0 then
    for _, m in ipairs(wanted) do
      if by_mount[m] then list[#list + 1] = by_mount[m] end
    end
    return list
  end
  local seen = {}
  for _, d in ipairs(all) do
    local real = d.dev:find("/", 1, true) and not d.dev:match("^/dev/loop") and not skipped(d.mount)
    -- The same numbers: the same file system, mounted again.
    local key = d.total .. ":" .. d.used .. ":" .. d.free
    if real and not seen[key] then
      seen[key] = true
      list[#list + 1] = d
    end
  end
  -- "/" first, then by mount point.
  table.sort(list, function(a, b)
    if (a.mount == "/") ~= (b.mount == "/") then return a.mount == "/" end
    return a.mount < b.mount
  end)
  return list
end

local function refresh()
  generation = generation + 1
  local mine = generation
  jantar.run("df -Pk 2>/dev/null", function(out)
    if mine ~= generation then return end
    -- df exits with 1 when one mount cannot be read, the others are still there.
    local list = parse(out or "")
    disks = #list > 0 and list or nil
    jantar.timer(every, function()
      if mine == generation then refresh() end
    end)
  end)
end

-- Used of what a user can fill (df's "Capacity": the blocks reserved for root left out).
local function share(d)
  local room = d.used + d.free
  if room <= 0 then return 0 end
  return d.used / room
end

-- Rounded up, as df does: 99.2 % full is not "99%".
local function percent(d)
  return string.format("%d%%", math.ceil(100 * share(d)))
end

local function size(kb)
  local gb = kb / 1048576
  if gb >= 1024 then return string.format("%.1f TB", gb / 1024) end
  if gb >= 10 then return string.format("%d GB", math.floor(gb + 0.5)) end
  return string.format("%.1f GB", gb)
end

local function full(d)
  return math.ceil(100 * share(d)) > warn
end

function p.init(cfg)
  every = math.min(math.max(tonumber(cfg.interval) or 60, 10), 3600)
  warn = tonumber(cfg.warn) or 90
  wanted = {}
  for m in tostring(cfg.mounts or ""):gmatch("[^,]+") do
    m = m:match("^%s*(.-)%s*$")
    if m ~= "" then wanted[#wanted + 1] = m end
  end
  w = words[jantar.lang()] or words.en
  refresh()
end

function p.click(button)
  if button == "left" then refresh() end
end

function p.view(place)
  if not disks then return nil end
  local first = disks[1]
  local any_full = false
  for _, d in ipairs(disks) do any_full = any_full or full(d) end
  if place == "desktop" then
    local lines = {}
    for i, d in ipairs(disks) do
      if i > 8 then break end
      lines[i] = string.format("%s  %s, %s %s%s", d.mount, percent(d), size(d.free), w.free, full(d) and " !" or "")
    end
    return { text = percent(first), value = share(first), dim = any_full, lines = lines }
  end
  return {
    text = first.mount .. " " .. percent(first) .. (any_full and " !" or ""),
    value = share(first),
    dim = any_full,
  }
end

return p
