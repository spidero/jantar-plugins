-- Internet radio, played by mpv.
-- A left click plays and stops, a middle click goes to the next station; the tile's menu
-- lists the stations. Nothing plays until a click.
-- [plugins.radio] stations = ""   (your own: a link, or "Name = https://… | https://…")
--                 language = ""   (such as polish; with a language or a genre the most popular
--                 genre = ""       stations come from radio-browser.info; such as jazz)
--                 volume = 70     (percent, when it starts)
--                 length = 40     (the longest text on the panel, in characters)
--
-- mpv is this plugin's service (jantar.service, Jantar 0.15): it ends with the widget and
-- with the shell. It writes to a small file in XDG_RUNTIME_DIR, where the song's title is read.
local p = {}

local MAX = 100
local MENU = 12 -- as many entries as a tile's menu holds
local PAGE = MENU - 1 -- stations at a time when there are more: the last entry shows the next ones
local EVERY = 3 -- seconds between looks at the title
local WAITS = { 2, 5, 10, 30, 60 } -- seconds before each next try
local GIVE_UP = 3 -- tries of a station that has not played yet
local STEADY = 30 -- seconds of playing after which the tries count anew

local BUILT_IN = {
  { "Radio 357", "https://stream.radio357.pl/" },
  { "Radio Nowy Świat", "https://stream.nowyswiat.online/mp3" },
  { "Radio Paradise", "https://stream.radioparadise.com/aac-128" },
  { "KEXP Seattle", "https://kexp.streamguys1.com/kexp160.aac" },
  { "FIP", "https://icecast.radiofrance.fr/fip-hifi.aac" },
  { "BBC World Service", "https://stream.live.vc.bbcmedia.co.uk/bbc_world_service" },
  { "Radio Swiss Jazz", "https://stream.srg-ssr.ch/srgssr/rsj/aac/192" },
  { "Radio Swiss Classic", "https://stream.srg-ssr.ch/srgssr/rsc_de/aac/192" },
  { "SomaFM Groove Salad", "https://ice6.somafm.com/groovesalad-128-mp3" },
  { "Nightride FM", "https://stream.nightride.fm/nightride.mp3" },
  { "Dance Wave!", "https://dancewave.online/dance.mp3" },
  { "Flamenco Radio", "https://rtva-live-radio.flumotion.com/rtva/flamenco.mp3" },
}

local texts = {
  off = { pl = "wyłączone", en = "off", de = "aus", es = "apagada", lt = "išjungta", lv = "izslēgts",
          et = "väljas", nb = "av", fr = "arrêtée" },
  connecting = { pl = "łączy się…", en = "connecting…", de = "verbindet…", es = "conectando…", lt = "jungiamasi…",
                 lv = "savienojas…", et = "ühendab…", nb = "kobler til…", fr = "connexion…" },
  playing = { pl = "gra", en = "playing", de = "läuft", es = "sonando", lt = "groja", lv = "skan",
              et = "mängib", nb = "spiller", fr = "en lecture" },
  waiting = { pl = "brak połączenia, próbuje ponownie", en = "no connection, trying again",
              de = "keine Verbindung, neuer Versuch", es = "sin conexión, reintentando",
              lt = "nėra ryšio, bandoma dar kartą", lv = "nav savienojuma, mēģina vēlreiz",
              et = "ühendus puudub, proovib uuesti", nb = "ingen forbindelse, prøver igjen",
              fr = "pas de connexion, nouvel essai" },
  failed = { pl = "ta stacja nie odpowiada", en = "this station does not answer", de = "dieser Sender antwortet nicht",
             es = "esta emisora no responde", lt = "ši stotis neatsako", lv = "šī stacija neatbild",
             et = "see jaam ei vasta", nb = "denne stasjonen svarer ikke", fr = "cette station ne répond pas" },
  missing = { pl = "brak programu mpv", en = "mpv is not installed", de = "mpv ist nicht installiert", es = "falta mpv",
              lt = "nėra mpv", lv = "nav mpv", et = "mpv puudub", nb = "mpv mangler", fr = "mpv n’est pas installé" },
  more = { pl = "Kolejne stacje", en = "More stations", de = "Weitere Sender", es = "Más emisoras", lt = "Daugiau stočių",
           lv = "Vēl stacijas", et = "Veel jaamu", nb = "Flere stasjoner", fr = "Autres stations" },
  bad = { pl = "wklejony link nie jest adresem http(s)://", en = "the pasted link is not an http(s):// address",
          de = "der eingefügte Link ist keine http(s)://-Adresse", es = "el enlace pegado no es una dirección http(s)://",
          lt = "įklijuota nuoroda nėra http(s):// adresas", lv = "ielīmētā saite nav http(s):// adrese",
          et = "kleebitud link pole http(s):// aadress", nb = "den limte lenken er ikke en http(s)://-adresse",
          fr = "le lien collé n’est pas une adresse http(s)://" },
  none = { pl = "nie znaleziono stacji, zostaje stała lista", en = "no such stations, the usual list stays",
           de = "keine solchen Sender, es bleibt die feste Liste", es = "sin emisoras así, queda la lista fija",
           lt = "tokių stočių nėra, lieka įprastas sąrašas", lv = "tādu staciju nav, paliek parastais saraksts",
           et = "selliseid jaamu pole, jääb tavaline loend", nb = "ingen slike stasjoner, den faste listen blir",
           fr = "aucune station trouvée, la liste habituelle reste" },
}

local stations, current = {}, 1
local page = 1
local own = {}
local volume, length = 70, 40
-- "off", "connecting", "playing", "waiting" (it ended, tried again) or "failed" (with `reason`).
local state, reason = "off", nil
local note = nil
local bad = false -- something in the own stations is not a link
local song = ""
-- One turn of mpv: what an earlier one still had under way is ignored.
local life = 0
local tries, played = 0, false
local file = nil -- mpv's output
local offset, rest = 0, ""
local mark = "" -- its first line: this turn's output, not an earlier one's

local function tr(key)
  local t = texts[key]
  return t[jantar.lang()] or t.en
end

-- A word for sh, in single quotes.
local function quote(s)
  return "'" .. s:gsub("'", "'\\''") .. "'"
end

-- One line of valid UTF-8 without spaces around it: names and titles come from outside.
local function clean(s)
  if not utf8.len(s) then s = s:gsub("[\128-\255]", "") end
  return (s:gsub("%c", " "):match("^%s*(.-)%s*$"))
end

-- At most n characters, with an ellipsis.
local function cut(s, n)
  if utf8.len(s) <= n then return s end
  return (s:sub(1, utf8.offset(s, n) - 1):gsub("%s+$", "")) .. "…"
end

local function is_stream(url)
  return url:match("^https?://[^%s%c]+$") ~= nil
end

local function pages()
  return #stations <= MENU and 1 or math.ceil(#stations / PAGE)
end

local function show_current()
  page = pages() == 1 and 1 or math.ceil(current / PAGE)
end

-- Your own stations first, then the others, each name and address once.
local function set_stations(others)
  local playing = stations[current]
  local list, seen = {}, {}
  for _, from in ipairs({ own, others }) do
    for _, s in ipairs(from) do
      local key = s[1]:lower()
      if #list < MAX and not seen[key] and not seen[s[2]] then
        seen[key], seen[s[2]] = true, true
        list[#list + 1] = s
      end
    end
  end
  stations, current = list, 1
  -- The one that plays, or the one of the last time.
  local name = state ~= "off" and playing and playing[1] or jantar.load("station")
  for i, s in ipairs(list) do
    if s[1] == name then current = i end
  end
  show_current()
end

-- "https://…", "Name = https://…", more of them with | between. A link without a name is
-- called after its address.
local function parse(text)
  local list = {}
  bad = false
  for part in text:gmatch("[^|\n]+") do
    local entry = clean(part)
    local name, url = entry:match("^([^=]-)%s*=%s*(https?://.*)$")
    if not name or name:match("^https?://") then
      name, url = entry:match("^https?://([^?#]+)"), entry
      name = name and name:gsub("^[^/]*@", ""):gsub("/+$", "")
    end
    if name and name ~= "" and is_stream(url) then
      list[#list + 1] = { cut(name, 40), url }
    elseif entry ~= "" then
      bad = true
      jantar.log("not a station: " .. entry)
    end
  end
  return list
end

local function encode(s)
  return (s:gsub("[^%w%-_.~]", function(c) return ("%%%02X"):format(c:byte()) end))
end

-- The stations of a language and a genre listened to most, from radio-browser.info.
local function search(language, genre, try)
  local url = "https://all.api.radio-browser.info/json/stations/search?limit=60&order=clickcount&reverse=true&hidebroken=true"
  if language ~= "" then url = url .. "&language=" .. encode(language) end
  if genre ~= "" then url = url .. "&tag=" .. encode(genre) end
  jantar.fetch(url, function(body, err)
    local found = body and jantar.json(body)
    if type(found) ~= "table" then
      jantar.log("radio-browser.info: " .. tostring(err or "not JSON"))
      -- At the start of a session the network may come later.
      if try < 10 then jantar.timer(60, function() search(language, genre, try + 1) end) end
      return
    end
    local list = {}
    for _, s in ipairs(found) do
      if type(s) == "table" and type(s.name) == "string" and type(s.url_resolved) == "string" then
        local name = cut(clean(s.name), 40)
        if name ~= "" and is_stream(s.url_resolved) then list[#list + 1] = { name, s.url_resolved } end
      end
    end
    note = #list == 0 and "none" or nil
    -- What plays stays on the list, although the search may not have it.
    if state ~= "off" and #list > 0 then table.insert(list, 1, stations[current]) end
    if #list > 0 then set_stations(list) end
  end)
end

local function stop()
  jantar.service_stop()
  life = life + 1
  state, reason, song = "off", nil, ""
end

-- mpv's new lines: it plays once it has opened the sound, and names each song.
local function look(mine)
  if life ~= mine then return end
  if offset == 0 and jantar.read_bytes(file, 0, #mark) == mark then offset = #mark end
  local new = offset > 0 and jantar.read_bytes(file, offset, 16384)
  if new and new ~= "" then
    offset = offset + #new
    local lines = rest .. new
    rest = lines:match("[^\n]*$"):sub(-4096)
    for line in lines:gmatch("([^\n]*)\n") do
      if line:match("^AO: ") then
        state, played = "playing", true
        jantar.timer(STEADY, function()
          if life == mine then tries = 0 end
        end)
      end
      local title = line:match("^%s*icy%-title:(.*)$")
      if title then song = clean(title) end
    end
  end
  jantar.timer(state == "playing" and EVERY or 0.5, function() look(mine) end)
end

local play

local function ended(code)
  life = life + 1
  song = ""
  tries = tries + 1
  if code == 127 or (tries >= GIVE_UP and not played) then
    state, reason = "failed", code == 127 and "missing" or "failed"
    return
  end
  state = "waiting"
  local mine = life
  jantar.timer(WAITS[math.min(tries, #WAITS)], function()
    if life == mine then play() end
  end)
end

function play()
  life = life + 1
  local mine = life
  if state ~= "waiting" then state = "connecting" end
  reason, song = nil, ""
  if not file then
    -- No /tmp: without a directory of the user's own nothing is written, and nothing plays.
    return jantar.run([[printf %s "${XDG_RUNTIME_DIR:?}/jantar-radio-$(basename -- "${WAYLAND_DISPLAY:-0}").log"]],
      function(out, code)
        if life ~= mine then return end
        if code ~= 0 or not out:match("^/") then
          state, reason = "failed", "failed"
          return jantar.log("no XDG_RUNTIME_DIR")
        end
        file = out
        play()
      end)
  end
  offset, rest, mark = 0, "", ("turn %d-%d\n"):format(os.time(), life)
  local f = quote(file)
  -- (Small buffers, but never no back buffer: without one mpv drops the songs' titles.)
  local command = "umask 077; rm -f -- " .. f .. "\nprintf '%s\\n' " .. quote(mark:sub(1, -2)) .. " >" .. f
    .. "\ncommand -v mpv >/dev/null || exit 127\nexec mpv --no-config --no-video --ytdl=no --load-scripts=no --no-input-terminal --term-status-msg="
    .. " --msg-level=all=error,cplayer=info,display-tags=info,ao=info --network-timeout=15 --demuxer-max-bytes=4MiB"
    .. " --demuxer-max-back-bytes=1MiB --audio-client-name=jantar-radio --title=" .. quote("Radio")
    .. " --force-media-title=" .. quote(stations[current][1]) .. " --volume=" .. volume
    .. " -- " .. quote(stations[current][2]) .. " >>" .. f .. " 2>&1"
  if not jantar.service(command, function(code)
    if life == mine then ended(code) end
  end) then
    state, reason = "failed", "failed"
    return
  end
  jantar.timer(0.5, function() look(mine) end)
end

local function choose(index, start)
  local on = start or (state ~= "off" and state ~= "failed")
  stop()
  current = index
  show_current()
  jantar.save("station", stations[current][1])
  tries, played = 0, false
  if on then play() end
end

function p.init(cfg)
  volume = math.floor(math.min(math.max(tonumber(cfg.volume) or 70, 0), 100))
  length = math.floor(math.min(math.max(tonumber(cfg.length) or 40, 10), 120))
  local mine = tostring(cfg.stations or "")
  own = parse(mine)
  -- A link just pasted is the station chosen, not only one more on the list.
  if (jantar.load("own") or "") ~= mine then
    jantar.save("own", mine)
    if own[1] then jantar.save("station", own[1][1]) end
  end
  set_stations(BUILT_IN)
  local language = clean(tostring(cfg.language or "")):lower()
  local genre = clean(tostring(cfg.genre or "")):lower()
  if language ~= "" or genre ~= "" then search(language, genre, 1) end
end

function p.click(button)
  if button == "middle" then
    choose(current % #stations + 1)
  elseif state == "off" or state == "failed" then
    choose(current, true)
  else
    stop()
  end
end

function p.menu(key)
  if key == "more" then
    page = page % pages() + 1
    return
  end
  local index = math.tointeger(tonumber(key))
  if index and stations[index] then choose(index, true) end
end

function p.view(place)
  local name = stations[current][1]
  local on = state == "playing"
  local icon = on and "media-playback-start" or "media-playback-stop"
  if place ~= "desktop" then
    local text = "Radio"
    if on then
      text = song ~= "" and song or name
    elseif state ~= "off" then
      text = name .. (state == "failed" and " !" or " …")
    end
    return { text = cut(text, length), icon = icon, dim = not on }
  end
  local menu = {}
  local first, last = 1, #stations
  if pages() > 1 then first, last = (page - 1) * PAGE + 1, math.min(page * PAGE, #stations) end
  for i = first, last do
    menu[#menu + 1] = { tostring(i), (i == current and "● " or "") .. stations[i][1] }
  end
  if pages() > 1 then menu[#menu + 1] = { "more", ("%s (%d/%d) →"):format(tr("more"), page, pages()) } end
  local lines = { on and song ~= "" and song or tr(reason or state) }
  if note then lines[#lines + 1] = tr(note) end
  if bad then lines[#lines + 1] = tr("bad") end
  return { text = cut(name, 30), icon = icon, dim = not on, lines = lines, menu = menu }
end

return p
