-- Internet radio, played by mpv.
-- A left click plays and stops, a middle click goes to the next station; the tile's menu
-- lists the stations. Nothing plays until a click.
-- [plugins.radio] station = ""    (one of the KNOWN below)
--                 stations = ""   (your own: a link, or "Name = https://… | https://…")
--                 language = ""   (such as polish; with a language or a genre the most popular
--                 genre = ""       stations come from radio-browser.info; such as jazz)
--                 volume = 70     (percent, when it starts)
--                 length = 40     (the longest text on the panel, in characters)
--
-- mpv is this plugin's service (jantar.service, Jantar 0.15): it ends with the widget and
-- with the shell. It writes to a small file in XDG_RUNTIME_DIR, where the song's title is read.
-- Stations that send no titles are asked on their own sites (ABOUT), only while they play.
local p = {}

local MAX = 100
local MENU = 12 -- as many entries as a tile's menu holds
local PAGE = MENU - 1 -- stations at a time when there are more: the last entry shows the next ones
local EVERY = 3 -- seconds between looks at the title
local WAITS = { 2, 5, 10, 30, 60 } -- seconds before each next try
local ASK = 30 -- seconds between questions to a station's site
local GIVE_UP = 3 -- tries of a station that has not played yet
local STEADY = 30 -- seconds of playing after which the tries count anew

-- The stations of the setting "station" (its choices in plugin.toml are these names).
local KNOWN = {
  ["Radio 357"] = "https://stream.radio357.pl/",
  ["Radio Nowy Świat"] = "https://stream.nowyswiat.online/mp3",
  ["RMF FM"] = "https://rs101-krk.rmfstream.pl/rmf_fm",
  ["RMF MAXX"] = "https://rs101-krk.rmfstream.pl/rmf_maxxx",
  ["RMF Classic"] = "https://rs101-krk.rmfstream.pl/rmf_classic",
  ["RMF24"] = "https://rs101-krk.rmfstream.pl/rmf_24",
  ["Radio ZET"] = "http://zet.cdn.eurozet.pl/zet-net.mp3",
  ["Antyradio"] = "https://an.cdn.eurozet.pl/ant-waw.mp3",
  ["Meloradio"] = "https://r.dcs.redcdn.pl/sc/o2/Eurozet/live/meloradio.livx?audio=5",
  ["Radio Plus"] = "https://pl.cdn.eurozet.pl/plu-waw.mp3",
  ["ESKA Warszawa"] = "https://waw.ic.smcdn.pl/2380-1.mp3",
  ["ESKA Gorąca 20"] = "https://waw.ic.smcdn.pl/6130-1.mp3",
  ["ESKA Rock"] = "https://ic2.smcdn.pl/5380-1.mp3",
  ["VOX FM"] = "https://ic2.smcdn.pl/3990-1.mp3",
  ["Złote Przeboje"] = "https://radiostream.pl/tuba9-1.mp3",
  ["TOK FM"] = "https://radiostream.pl/tuba10-1.mp3",
  ["Polskie Radio Jedynka"] = "https://stream11.polskieradio.pl/pr1/pr1.sdp/playlist.m3u8",
  ["Polskie Radio Dwójka"] = "https://stream12.polskieradio.pl/pr2/pr2.sdp/playlist.m3u8",
  ["Polskie Radio Trójka"] = "https://stream13.polskieradio.pl/pr3/pr3.sdp/playlist.m3u8",
  ["Polskie Radio 24"] = "https://stream15.polskieradio.pl/pr24/pr24.sdp/playlist.m3u8",
  ["Radio Republika"] = "https://ssl-1.radiotvrepublika.pl:12698/stream",
  ["Radio Wnet"] = "http://audio.radiownet.pl:8000/stream",
  ["Radio Maryja"] = "http://198.50.238.178:5946/stream",
  ["Radio Party"] = "https://s2.radioparty.pl:8015/stream",
  ["BBC World Service"] = "https://stream.live.vc.bbcmedia.co.uk/bbc_world_service",
  ["Capital UK"] = "https://media-ssl.musicradio.com/CapitalUK",
  ["Heart 80s"] = "https://media-ssl.musicradio.com/Heart80sMP3",
  ["Radio Paradise"] = "https://stream.radioparadise.com/aac-128",
  ["KEXP Seattle"] = "https://kexp.streamguys1.com/kexp160.aac",
  ["SomaFM Groove Salad"] = "https://ice6.somafm.com/groovesalad-128-mp3",
  ["NPR"] = "https://npr-ice.streamguys1.com/live.mp3",
  ["Classic Vinyl HD"] = "https://icecast.walmradio.com:8443/classic",
  ["WWOZ New Orleans"] = "https://www.wwoz.org/listen/hi",
  ["YourClassical Relax"] = "https://relax.stream.publicradio.org/relax.mp3",
  ["SWR3"] = "https://liveradio.swr.de/sw282p3/swr3/play.mp3",
  ["1LIVE"] = "https://wdr-1live-live.icecastssl.wdr.de/wdr/1live/live/mp3/128/stream.mp3",
  ["Bayern 3"] = "https://dispatcher.rndfnk.com/br/br3/live/mp3/mid",
  ["Deutschlandfunk"] = "https://st01.sslstream.dlf.de/dlf/01/128/mp3/stream.mp3",
  ["radioeins"] = "https://radioeins.de/stream",
  ["RADIO BOB! Classic Rock"] = "https://streams.radiobob.de/bob-classicrock/mp3-192/streams.radiobob.de/",
  ["90s90s"] = "https://streams.90s90s.de/pop/mp3-192/streams.90s90s.de/",
  ["Nightride FM"] = "https://stream.nightride.fm/nightride.mp3",
  ["Hitradio Ö3"] = "https://orf-live.ors-shoutcast.at/oe3-q2a",
  ["FM4"] = "https://orf-live.ors-shoutcast.at/fm4-q2a",
  ["Radio Swiss Jazz"] = "https://stream.srg-ssr.ch/srgssr/rsj/aac/192",
  ["Radio Swiss Classic"] = "https://stream.srg-ssr.ch/srgssr/rsc_de/aac/192",
  ["FIP"] = "https://icecast.radiofrance.fr/fip-hifi.aac",
  ["France Info"] = "https://icecast.radiofrance.fr/franceinfo-hifi.aac",
  ["France Inter"] = "https://icecast.radiofrance.fr/franceinter-hifi.aac",
  ["France Culture"] = "https://icecast.radiofrance.fr/franceculture-hifi.aac",
  ["Europe 1"] = "https://europe1.lmn.fm/europe1.mp3",
  ["Skyrock"] = "https://icecast.skyrock.net/s/natio_mp3_128k",
  ["Cadena 100"] = "https://cadena100-streamers-mp3.flumotion.com/cope/cadena100.mp3",
  ["LOS40 Classic"] = "https://playerservices.streamtheworld.com/api/livestream-redirect/LOS40_CLASSIC.mp3",
  ["Cadena Dial"] = "https://playerservices.streamtheworld.com/api/livestream-redirect/CADENADIAL.mp3",
  ["Flamenco Radio"] = "https://rtva-live-radio.flumotion.com/rtva/flamenco.mp3",
  ["Rai Radio 1"] = "https://icestreaming.rai.it/1.mp3",
  ["Rai Radio 3"] = "https://icestreaming.rai.it/3.mp3",
  ["Radio 105"] = "https://icecast.unitedradio.it/Radio105.mp3",
  ["Virgin Radio Italy"] = "https://icy.unitedradio.it/Virgin.mp3",
  ["Rádio Comercial"] = "https://stream-hls.bauermedia.pt/comercial.aac/playlist.m3u8",
  ["Antena 1 Fado"] = "https://radiocast.rtp.pt/antena1fado80a.mp3",
  ["Antena 1 São Paulo"] = "http://antena1.newradio.it/stream",
  ["NPO Radio 1"] = "https://icecast.omroep.nl/radio1-bb-mp3",
  ["NPO Radio 2"] = "https://icecast.omroep.nl/radio2-bb-mp3",
  ["Qmusic"] = "https://icecast-qmusicnl-cdp.triple-it.nl/Qmusic_nl_live.mp3",
  ["Studio Brussel"] = "https://icecast.vrtcdn.be/stubru-high.mp3",
  ["ČRo Radiožurnál"] = "https://icecast8.play.cz/cro1-128.mp3",
  ["Evropa 2"] = "https://playerservices.streamtheworld.com/api/livestream-redirect/EVROPA2AAC.aac",
  ["Rádio Beat"] = "https://icecast2.play.cz/beat128aac",
  ["Rádio Expres"] = "https://stream.bauermedia.sk/128.mp3",
  ["Fun rádio"] = "https://stream.funradio.sk:8000/fun128.mp3",
  ["Хіт FM"] = "https://online.hitfm.ua/HitFM_HD",
  ["Kiss FM Ukraine"] = "https://online.kissfm.ua/KissFM_HD",
  ["Люкс FM"] = "https://icecastdc.luxnet.ua/lux_mp3_128",
  ["M-1 Plius"] = "https://radio.m-1.fm/m1plius/mp3",
  ["Relax FM"] = "https://stream1.relaxfm.lt/relaxfm128.mp3",
  ["Žinių radijas"] = "https://netradio.ziniur.lt/ziniur.mp3",
  ["Latvijas Radio 1"] = "http://lr1mp1.latvijasradio.lv:8012/;",
  ["Latvijas Radio 2"] = "https://muste.latvijasradio.lv/shoutcast/mp4:lr2a.stream/playlist.m3u8",
  ["Radio SWH"] = "http://80.232.162.149:8000/swh96mp3",
  ["Vikerraadio"] = "https://icecast.err.ee/vikerraadio.mp3",
  ["Star FM Eesti"] = "https://ice.leviracloud.eu/star320-mp3",
  ["Retro FM Eesti"] = "https://stream.skymedia.ee/live/RETRO",
  ["NRK P3"] = "https://cdn0-47115-liveicecast0.dna.contentdelivery.net/p3_mp3_h",
  ["NRK Jazz"] = "https://cdn0-47115-liveicecast0.dna.contentdelivery.net/jazz_mp3_h",
  ["P4 Norge"] = "https://p4.p4groupaudio.com/P04_AH",
  ["Sveriges Radio P1"] = "https://live1.sr.se/p1-aac-320",
  ["Sveriges Radio P3"] = "https://edge1.sr.se/p3-aac-320",
  ["RIX FM"] = "https://fm01-ice.stream.khz.se/fm01_mp3",
  ["DR P3"] = "https://live-icy.dr.dk/A/A05H.mp3",
  ["DR P8 Jazz"] = "https://live-icy.dr.dk/A/A22H.mp3",
  ["YleX"] = "https://icecast.live.yle.fi/radio/YleX/icecast.audio",
  ["Yle Radio Suomi"] = "https://icecast.live.yle.fi/radio/YleRS/icecast.audio",
  ["Retro Rádió"] = "https://icast.connectmedia.hu/5001/live.mp3",
  ["Kossuth Rádió"] = "https://mr-stream.connectmedia.hu/4736/mr1.mp3",
  ["Dance Wave!"] = "https://dancewave.online/dance.mp3",
  ["Kiss FM România"] = "https://live.kissfm.ro/kissfm.aacp",
  ["Magic FM România"] = "https://live.magicfm.ro/magicfm.aacp",
  ["Pepper 96.6"] = "https://stream.radiojar.com/pepper",
  ["Sfera 102.2"] = "https://sfera.live24.gr/sfera4132",
  ["Power FM"] = "https://live.powerapp.com.tr/powerfmadver/mpeg/icecast.audio",
  ["Best FM"] = "https://ssldyg.radyotvonline.com/best/bestfm.stream/playlist.m3u8",
  ["NHK World Radio"] = "https://nhkworld-radio.nhkworld.jp/hls/live/nhkworld-radio-media2/index.m3u8",
  ["Japan City Pop"] = "https://play.streamafrica.net/japancitypop",
}

-- Stations whose stream carries no texts, but whose site says what is on: how to ask, and which.
local ABOUT = {
  ["Radio ZET"] = { "eurozet", "radiozet" },
  ["Antyradio"] = { "eurozet", "antyradio" },
  ["Meloradio"] = { "eurozet", "zetgold" },
  ["Radio Plus"] = { "zpr", "4990", "sc-aCKr-evLx-Muad" },
  ["TOK FM"] = { "tok" },
  ["Polskie Radio Jedynka"] = { "pr", 1 },
  ["Polskie Radio Dwójka"] = { "pr", 2 },
  ["Polskie Radio Trójka"] = { "pr", 3 },
  ["Polskie Radio 24"] = { "pr", 6 },
  ["France Inter"] = { "france", 1 },
  ["France Info"] = { "france", 2 },
  ["France Culture"] = { "france", 5 },
  ["FIP"] = { "france", 7 },
}

-- Without a language and a genre: a few of them from several countries.
local BUILT_IN = {}
for i, name in ipairs({
  "Radio 357", "Radio Nowy Świat", "Radio Paradise", "KEXP Seattle", "FIP", "BBC World Service",
  "Radio Swiss Jazz", "Radio Swiss Classic", "SomaFM Groove Salad", "Nightride FM", "Dance Wave!",
  "Flamenco Radio",
}) do BUILT_IN[i] = { name, KNOWN[name] } end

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
local chosen = {} -- the setting "station"
local last = {} -- what was on last time, when it is on again after a changed setting
local volume, length = 70, 40
-- "off", "connecting", "playing", "waiting" (it ended, tried again) or "failed" (with `reason`).
local state, reason = "off", nil
local note = nil
local bad = false -- something in the own stations is not a link
local song = ""
-- What the station's site says: { text, from, to } in seconds since 1970, of songs and programmes.
local songs, shows = {}, {}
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

-- A title as a radio's display would show it: some stations send codes, the time and length
-- between ~, or their own name, alone or before the title.
local function tidy(title, name)
  local s = title:gsub("\\u(%x%x%x%x)", function(x)
    local c = tonumber(x, 16)
    return (c < 0xD800 or c > 0xDFFF) and utf8.char(c) or ""
  end):gsub("&amp;", "&")
  s = clean(s)
  local artist, what = s:match("^([^~]+)~([^~]+)~")
  if artist then s = artist .. " - " .. what end
  s = s:gsub("^[%s*/]+", "")
  if s:match("^[%u%d]+_[%u%d_]+$") then return "" end
  for _, n in ipairs({ name:lower(), "radio " .. name:lower() }) do
    if s:lower():sub(1, #n) == n then
      local after = s:sub(#n + 1)
      after = after == "" and "" or after:match("^%s*:%s+(.*)$") or after:match("^%s+%-%s*(.*)$")
      if after then return after end
    end
  end
  return s
end

-- Seconds since 1970 of a time in Poland, which need not be this computer's time zone.
local function warsaw(y, m, d, hour, min, sec)
  y, m, d = tonumber(y), tonumber(m), tonumber(d)
  hour, min, sec = tonumber(hour), tonumber(min), tonumber(sec) or 0
  if not (y and m and d and hour and min) then return nil end
  local a = m <= 2 and y - 1 or y
  local days = 365 * a + a // 4 - a // 100 + a // 400 + (153 * ((m + 9) % 12) + 2) // 5 + d - 719469
  -- Summer time: from the last Sunday of March to the last one of October (both have 31 days).
  local summer = m > 3 and m < 10
  if m == 3 or m == 10 then
    local sunday = 31 - (days + 31 - d + 4) % 7
    local past = d > sunday or d == sunday and hour >= (m == 3 and 2 or 3)
    summer = past == (m == 3)
  end
  return days * 86400 + hour * 3600 + min * 60 + sec - (summer and 7200 or 3600)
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
  for _, from in ipairs({ chosen, own, last, others }) do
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
  local name = state ~= "off" and playing and playing[1] or (jantar.load("station") or ""):match("^[^\n]*")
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

local function remember(s)
  jantar.save("station", s[1] .. "\n" .. s[2])
end

local function stop()
  jantar.delete("on")
  jantar.service_stop()
  life = life + 1
  state, reason, song = "off", nil, ""
  songs, shows = {}, {}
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
      if title then song = tidy(title, stations[current][1]) end
    end
  end
  jantar.timer(state == "playing" and EVERY or 0.5, function() look(mine) end)
end

local MONTHS = { Jan = 1, Feb = 2, Mar = 3, Apr = 4, May = 5, Jun = 6, Jul = 7, Aug = 8, Sep = 9, Oct = 10, Nov = 11, Dec = 12 }

local function text(...)
  local parts = {}
  for _, s in ipairs({ ... }) do
    s = type(s) == "string" and clean(s) or ""
    if s ~= "" then parts[#parts + 1] = s end
  end
  return table.concat(parts, " - ")
end

-- How each site is asked: { address, function(answer) } with the answer as Lua tables.
local SITES = {
  eurozet = function(id)
    return { { "https://rds.eurozet.pl/reader/var/" .. id .. ".json", function(d)
      local now = d.now
      local from = warsaw(tostring(now.startDate):match("^(%d+)-(%d+)-(%d+) (%d+):(%d+):(%d+)"))
      if not from then return end
      -- The last song stays there after its end; some stations give no length.
      songs = { { text(now.artist, now.title), from - 60, from + (tonumber(now.duration) or 300) + 15 } }
    end } }
  end,
  zpr = function(id, site)
    local now = os.time()
    return { { "https://front-api.grupazprmedia.pl/music/v2/now_playing/" .. id .. "/", function(d)
      local s = d.current
      songs = s and { { text(table.concat(s.artists or {}, ", "), s.name), now, now + 3 * ASK } } or {}
    end }, { "https://front-api.grupazprmedia.pl/radios/v1/current_program/" .. site .. "/", function(d)
      shows = { { text(d.name, d.host), now, now + 3 * ASK } }
    end } }
  end,
  tok = function()
    return { { "https://api.podcast.radioagora.pl/api/nowPlayingForMobile", function(d)
      local list = {}
      for _, from in ipairs({ d.current or {}, d.next or {} }) do
        for _, s in ipairs(from) do
          local function at(key) return warsaw(tostring(s[key]):match("^(%d+)-(%d+)-(%d+) (%d+):(%d+)")) end
          list[#list + 1] = { text(s.name, s.title), at("start_datetime"), at("end_datetime") }
        end
      end
      shows = list
    end, 600 } }
  end,
  pr = function(id)
    return { { "https://apipr.polskieradio.pl/api/mainschedule/?Program=" .. id, function(d)
      local list = {}
      for _, s in ipairs(d.Schedule or {}) do
        local function at(key)
          local day, month, year, h, m, sec = tostring(s[key]):match("(%d+) (%a+) (%d+) (%d+):(%d+):(%d+)")
          return warsaw(year, MONTHS[month], day, h, m, sec)
        end
        list[#list + 1] = { text(s.Title), at("StartHour"), at("StopHour") }
      end
      shows = list
    end, 1800 } }
  end,
  france = function(id)
    return { { "https://api.radiofrance.fr/livemeta/live/" .. id .. "/webrf_webradio_player", function(d)
      local now = d.now
      local from, to = tonumber(now.startTime), tonumber(now.endTime)
      if now.songUuid then
        songs = { { text(now.secondLine, now.firstLine), from, to } }
      else
        songs, shows = {}, { { text(now.firstLine), from, to } }
      end
    end } }
  end,
}

-- What is on now, of a list from the station's site.
local function current_of(list)
  local now = os.time()
  for _, s in ipairs(list) do
    if s[1] ~= "" and s[2] and s[3] and s[2] <= now and now < s[3] then return s[1] end
  end
  return ""
end

-- Asks the site of the station that plays; a whole day's list is asked for less often.
local function ask(mine, asked)
  if life ~= mine then return end
  local s = stations[current]
  local about = KNOWN[s[1]] == s[2] and ABOUT[s[1]]
  if not about then return end
  for i, q in ipairs(state == "playing" and SITES[about[1]](about[2], about[3]) or {}) do
    if os.time() - (asked[i] or 0) >= (q[3] or 0) then
      asked[i] = os.time()
      jantar.fetch(q[1], function(body, err)
        if life ~= mine then return end
        -- (Eurozet wraps it in a function call, others may start with a byte order mark.)
        local d = body and jantar.json(body:match("^[^{]*({.*})[^}]*$") or "")
        local ok = type(d) == "table" and pcall(q[2], d)
        if not ok then
          if q[3] then asked[i] = os.time() - q[3] + 60 end
          jantar.log("what is on: " .. tostring(err or "an unknown answer"))
        end
      end)
    end
  end
  jantar.timer(state == "playing" and ASK or 1, function() ask(mine, asked) end)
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
  ask(mine, {})
end

local function choose(index, start)
  local on = start or (state ~= "off" and state ~= "failed")
  stop()
  current = index
  show_current()
  remember(stations[current])
  tries, played = 0, false
  if on then
    jantar.save("on", "1")
    play()
  end
end

function p.init(cfg)
  volume = math.floor(math.min(math.max(tonumber(cfg.volume) or 70, 0), 100))
  length = math.floor(math.min(math.max(tonumber(cfg.length) or 40, 10), 120))
  own = parse(tostring(cfg.stations or ""))
  local name = tostring(cfg.station or "")
  if KNOWN[name] then chosen = { { name, KNOWN[name] } } end
  -- A station just chosen in the settings, or a link just pasted, is the one that plays.
  local function changed(key, value)
    if (jantar.load(key) or "") == value then return false end
    jantar.save(key, value)
    return true
  end
  local pasted, picked = changed("own", tostring(cfg.stations or "")), changed("chosen", name)
  if pasted and own[1] then remember(own[1]) end
  if picked and chosen[1] then remember(chosen[1]) end
  -- A changed setting loads the plugin again and so ends mpv: it goes on if it was on. The
  -- settings are the same when a session starts, and then nothing plays.
  local all = {}
  for _, key in ipairs({ "station", "language", "genre", "stations", "volume", "length" }) do
    all[#all + 1] = tostring(cfg[key])
  end
  local on = jantar.load("on") ~= nil
  local resume = changed("settings", table.concat(all, "\n")) and on
  if resume then
    local n, url = (jantar.load("station") or ""):match("^([^\n]+)\n(.+)$")
    if n then last = { { n, url } } end
  end
  set_stations(BUILT_IN)
  local language = clean(tostring(cfg.language or "")):lower()
  local genre = clean(tostring(cfg.genre or "")):lower()
  if language ~= "" or genre ~= "" then search(language, genre, 1) end
  if resume then choose(current, true) elseif on then jantar.delete("on") end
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
  local title, show = "", ""
  if on then
    title = song ~= "" and song or current_of(songs)
    show = current_of(shows)
    if title == "" then title, show = show, "" end
  end
  local icon = on and "media-playback-start" or "media-playback-stop"
  if place ~= "desktop" then
    local text = "Radio"
    if on then
      text = title ~= "" and title or name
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
  -- What is on is the tile's `body`, wrapped to its width; the rest are lines.
  local body = title ~= "" and cut(title, 200) .. (show ~= "" and "\n" .. cut(show, 200) or "") or nil
  local lines = {}
  if not body then lines[1] = tr(reason or state) end
  if note then lines[#lines + 1] = tr(note) end
  if bad then lines[#lines + 1] = tr("bad") end
  return { text = cut(name, 30), icon = icon, dim = not on, body = body, lines = lines, menu = menu }
end

return p
