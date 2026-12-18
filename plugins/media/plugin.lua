-- The song or video playing, from MPRIS players through playerctl.
-- Every player is asked; the one playing wins, then a paused one.
-- A left click is play/pause, a middle click the next track.
-- [plugins.media] player = ""    (e.g. "spotify"; empty: the one playing)
--                 length = 40    (the longest text on the panel, in characters)
--                 interval = 2   (seconds, 1-10)
local p = {}
local every, length, player = 2, 40, ""
local now = nil -- { status, instance, name, artist, title, album, position, total }
local generation = 0

local SEP = "\t"
local FORMAT = table.concat({ "{{status}}", "{{playerInstance}}", "{{playerName}}", "{{artist}}", "{{title}}",
  "{{album}}", "{{position}}", "{{mpris:length}}" }, SEP)

local words = {
  pl = { Playing = "Odtwarzanie", Paused = "Wstrzymano", nothing = "Nic nie gra" },
  en = { Playing = "Playing", Paused = "Paused", nothing = "Nothing playing" },
  de = { Playing = "Wiedergabe", Paused = "Angehalten", nothing = "Keine Wiedergabe" },
  es = { Playing = "Reproduciendo", Paused = "En pausa", nothing = "No suena nada" },
  lt = { Playing = "Groja", Paused = "Pristabdyta", nothing = "Niekas negroja" },
  lv = { Playing = "Atskaņo", Paused = "Pauzēts", nothing = "Nekas netiek atskaņots" },
  et = { Playing = "Mängib", Paused = "Peatatud", nothing = "Midagi ei mängi" },
  nb = { Playing = "Spiller", Paused = "Pauset", nothing = "Ingenting spilles" },
  fr = { Playing = "Lecture", Paused = "En pause", nothing = "Aucune lecture" },
}
local w = words.en

-- Single quotes for sh.
local function quote(s)
  return "'" .. s:gsub("'", "'\\''") .. "'"
end

local function command()
  local who = player ~= "" and ("-p " .. quote(player)) or "-a"
  return "playerctl " .. who .. " metadata --format " .. quote(FORMAT) .. " 2>/dev/null"
end

local function pick(out)
  local best, best_rank = nil, 0
  for line in out:gmatch("[^\n]+") do
    local f, i = {}, 1
    -- Split on tabs, keeping empty fields.
    for field in (line .. SEP):gmatch("(.-)" .. SEP) do f[i], i = field, i + 1 end
    local status = f[1]
    local rank = (status == "Playing" and 3) or (status == "Paused" and 2) or 0
    if rank > best_rank and (f[5] or "") ~= "" then
      best, best_rank = {
        status = status, instance = f[2], name = f[3], artist = f[4], title = f[5], album = f[6] or "",
        position = tonumber(f[7] or ""), total = tonumber(f[8] or ""),
      }, rank
    end
  end
  return best
end

local function poll()
  generation = generation + 1
  local mine = generation
  jantar.run(command(), function(out)
    if mine ~= generation then return end
    -- playerctl exits with 1 when there is no player: nothing playing.
    now = pick(out or "")
    jantar.timer(every, function()
      if mine == generation then poll() end
    end)
  end)
end

-- At most n characters (UTF-8), with an ellipsis.
local function cut(s, n)
  if utf8.len(s) == nil or utf8.len(s) <= n then return s end
  return (s:sub(1, utf8.offset(s, n) - 1):gsub("%s+$", "")) .. "…"
end

local function pretty(name)
  if name == "" then return name end
  return name:sub(1, 1):upper() .. name:sub(2)
end

function p.init(cfg)
  every = math.min(math.max(tonumber(cfg.interval) or 2, 1), 10)
  length = math.min(math.max(tonumber(cfg.length) or 40, 10), 120)
  player = tostring(cfg.player or ""):match("^%s*(.-)%s*$")
  w = words[jantar.lang()] or words.en
  poll()
end

function p.click(button)
  if not now then return end
  local action = (button == "left" and "play-pause") or (button == "middle" and "next")
  if not action then return end
  jantar.run("playerctl -p " .. quote(now.instance) .. " " .. action .. " 2>/dev/null", function()
    poll()
  end)
end

function p.view(place)
  if not now then
    if place == "desktop" then return { text = "–", icon = "media-playback-stop", dim = true, lines = { w.nothing } } end
    return nil
  end
  local playing = now.status == "Playing"
  local icon = playing and "media-playback-start" or "media-playback-pause"
  if place ~= "desktop" then
    local text = now.artist ~= "" and (now.artist .. " – " .. now.title) or now.title
    return { text = cut(text, length), icon = icon, dim = not playing }
  end
  local lines = {}
  if now.artist ~= "" then lines[#lines + 1] = cut(now.artist, 60) end
  if now.album ~= "" then lines[#lines + 1] = cut(now.album, 60) end
  lines[#lines + 1] = pretty(now.name) .. ": " .. (w[now.status] or now.status)
  local v = {
    title = pretty(now.name),
    text = cut(now.title, 30),
    icon = icon,
    dim = not playing,
    lines = lines,
  }
  if now.position and now.total and now.total > 0 then
    v.value = math.min(math.max(now.position / now.total, 0), 1)
  end
  return v
end

return p
