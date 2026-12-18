-- How many package updates are waiting, from the system's package manager:
--   apt     apt-get -s dist-upgrade (a simulation: no root, no lock; "-security" origins counted apart)
--   pacman  checkupdates (pacman-contrib: its own copy of the sync database), else pacman -Qu
--   dnf     dnf -C check-update (the cached metadata dnf-makecache keeps fresh)
--   apk     apk list -u
-- A left click opens the upgrade in Jantar's terminal, a middle click checks again.
-- [plugins.updates] interval = 60     (minutes, 15-1440)
--                   hide_zero = true  (no widget on the panel when up to date)
--                   command = ""      (the upgrade; empty: the manager's own)
local p = {}
local every, hide_zero, command = 60 * 60, true, ""
local manager = nil       -- "apt", "pacman", "dnf" or "apk"
local found = nil         -- { names, security } of the last check
local failed = false      -- the last check failed (kept: the one before it)
local generation = 0

local DETECT = "for m in apt-get pacman dnf apk; do command -v $m >/dev/null 2>&1 && { echo $m; break; }; done"

local CHECK = {
  apt = "apt-get -s -o Debug::NoLocking=1 dist-upgrade 2>/dev/null | grep '^Inst '",
  pacman = "if command -v checkupdates >/dev/null 2>&1; then checkupdates; else pacman -Qu; fi 2>/dev/null",
  dnf = "dnf -q -C check-update 2>/dev/null",
  apk = "apk list -u 2>/dev/null",
}
-- Exit codes that mean "checked": grep finds no line (1), checkupdates has none (2),
-- dnf has some (100). pacman -Qu exits 1 when it has none.
local FINE = {
  apt = { [0] = true, [1] = true },
  pacman = { [0] = true, [2] = true, [1] = "if empty" },
  dnf = { [0] = true, [100] = true },
  apk = { [0] = true },
}
local UPGRADE = {
  apt = "sudo apt full-upgrade",
  pacman = "sudo pacman -Syu",
  dnf = "sudo dnf upgrade",
  apk = "sudo apk upgrade",
}

local words = {
  pl = { none = "Wszystko aktualne", security = "Bezpieczeństwa: %d", more = "i %d więcej",
         failed = "Nie udało się sprawdzić", enter = "Naciśnij Enter, aby zamknąć" },
  en = { none = "Up to date", security = "Security: %d", more = "and %d more",
         failed = "The check failed", enter = "Press Enter to close" },
  de = { none = "Alles aktuell", security = "Sicherheit: %d", more = "und %d weitere",
         failed = "Prüfung fehlgeschlagen", enter = "Zum Schließen Enter drücken" },
  es = { none = "Todo al día", security = "Seguridad: %d", more = "y %d más",
         failed = "No se pudo comprobar", enter = "Pulse Intro para cerrar" },
  lt = { none = "Viskas atnaujinta", security = "Saugumo: %d", more = "ir dar %d",
         failed = "Nepavyko patikrinti", enter = "Paspauskite Enter, kad uždarytumėte" },
  lv = { none = "Viss ir atjaunināts", security = "Drošības: %d", more = "un vēl %d",
         failed = "Pārbaude neizdevās", enter = "Nospiediet Enter, lai aizvērtu" },
  et = { none = "Kõik on ajakohane", security = "Turva: %d", more = "ja veel %d",
         failed = "Kontroll ebaõnnestus", enter = "Sulgemiseks vajuta Enter" },
  nb = { none = "Alt er oppdatert", security = "Sikkerhet: %d", more = "og %d til",
         failed = "Sjekken mislyktes", enter = "Trykk Enter for å lukke" },
  fr = { none = "Tout est à jour", security = "Sécurité : %d", more = "et %d de plus",
         failed = "La vérification a échoué", enter = "Appuyez sur Entrée pour fermer" },
}
local w = words.en

-- Package names (and how many are security updates) from a check's output.
local function parse(out)
  local names, security = {}, 0
  for line in out:gmatch("[^\n]+") do
    local name
    if manager == "apt" then
      name = line:match("^Inst (%S+)")
      if name and line:find("%-[Ss]ecurity") then security = security + 1 end
    elseif manager == "pacman" then
      name = line:match("^(%S+) %S+ %-> %S+")
    elseif manager == "dnf" then
      -- "name.arch  version  repo"; dnf ends the list with "Obsoleting packages".
      if line:match("^Obsoleting") then break end
      name = line:match("^(%S+)%.[%w_]+%s+%S+%s+%S+%s*$")
    elseif manager == "apk" then
      name = line:find("upgradable from:", 1, true) and line:match("^(%S-)%-%d")
    end
    if name then names[#names + 1] = name end
  end
  return { names = names, security = security }
end

local check

local function schedule(seconds)
  local mine = generation
  jantar.timer(seconds, function()
    if mine == generation then check() end
  end)
end

function check()
  generation = generation + 1
  local mine = generation
  if not manager then
    jantar.run(DETECT, function(out)
      if mine ~= generation then return end
      local m = (out or ""):match("%S+")
      if m == "apt-get" then m = "apt" end
      if not CHECK[m] then
        -- No known package manager: nothing to show, ever.
        return
      end
      manager = m
      check()
    end)
    return
  end
  jantar.run(CHECK[manager], function(out, code)
    if mine ~= generation then return end
    local fine = FINE[manager][code]
    if fine == "if empty" then fine = (out or ""):match("%S") == nil end
    if fine then
      found, failed = parse(out or ""), false
    else
      failed = true
    end
    schedule(failed and math.min(every, 15 * 60) or every)
  end)
end

-- Single quotes for sh.
local function quote(s)
  return "'" .. s:gsub("'", "'\\''") .. "'"
end

function p.init(cfg)
  every = math.min(math.max(tonumber(cfg.interval) or 60, 15), 1440) * 60
  hide_zero = cfg.hide_zero ~= false
  command = tostring(cfg.command or ""):match("^%s*(.-)%s*$")
  w = words[jantar.lang()] or words.en
  check()
end

function p.click(button)
  if button == "middle" then
    check()
  elseif button == "left" then
    local upgrade = command ~= "" and command or (manager and UPGRADE[manager])
    if not upgrade then return end
    local script = upgrade .. "; echo; printf '%s ' " .. quote(w.enter) .. "; read -r _"
    jantar.spawn("jantar-term -e sh -c " .. quote(script))
    -- Look again after the upgrade has had time to run.
    schedule(120)
  end
end

function p.view(place)
  if not found then
    if place == "desktop" and failed then return { text = "–", dim = true, lines = { w.failed } } end
    return nil
  end
  local count = #found.names
  local icon = found.security > 0 and "software-update-urgent" or "software-update-available"
  if place ~= "desktop" then
    if count == 0 and hide_zero then return nil end
    return { text = tostring(count), icon = icon, dim = failed or count == 0 }
  end
  local lines = {}
  if count == 0 then lines[1] = w.none end
  if found.security > 0 then lines[1] = string.format(w.security, found.security) end
  local room = 7 - #lines
  for i, name in ipairs(found.names) do
    if i > room then
      lines[#lines + 1] = string.format(w.more, count - room)
      break
    end
    lines[#lines + 1] = name
  end
  if failed then lines[math.min(#lines + 1, 8)] = w.failed end
  return { text = tostring(count), icon = icon, dim = failed, lines = lines }
end

return p
