local h = ...
local WHERE = [[printf %s "${XDG_RUNTIME_DIR:?}/jantar-radio-$(basename -- "${WAYLAND_DISPLAY:-0}").log"]]
local LOG = "/run/user/1000/jantar-radio-wayland-0.log"
h.commands[WHERE] = { LOG, 0 }

-- What mpv has written in this turn: after the line the plugin marks it with.
local function log(text)
  h.files[LOG] = text and h.service:match("printf '%%s\\n' '(turn [%d-]+)'") .. "\n" .. text
end

local function url() return h.service and h.service:match(" %-%- '(https?://.-)' >>") end

-- Nothing plays by itself.
local p = h.load()
h.tick()
h.eq(h.service, nil, "silent until a click")
h.eq(p.view("panel"), { text = "Radio", icon = "media-playback-stop", dim = true }, "panel: off, faded")
local v = p.view("desktop")
h.eq({ v.text, v.lines, #v.menu }, { "Radio 357", { "off" }, 12 }, "tile: the first station, twelve in the menu")
h.eq(v.menu[1], { "1", "● Radio 357" }, "menu: the chosen one is marked")

-- A click plays; the title comes from mpv's output, also in two pieces.
p.click("left")
h.tick()
h.eq(url(), "https://stream.radio357.pl/", "left click: mpv with the station")
h.ok(h.service:find("--demuxer-max-back-bytes=1MiB", 1, true), "a back buffer: mpv gives no titles without one")
h.ok(h.service:find("--volume=70", 1, true), "the volume from the settings")
h.eq(p.view("desktop").lines, { "connecting…" }, "connecting")
h.files[LOG] = "turn 1-1\n icy-title: Old\nAO: [pipewire]\n"
h.tick()
h.eq(p.view("desktop").lines, { "connecting…" }, "an earlier turn's output is not read")
log("● Audio  --aid=1  (mp3)\nFile tags:\n icy-title: Kult - Baranek\nAO: [pipewire] 44100Hz stereo\n")
h.tick()
h.eq(p.view("panel"), { text = "Kult - Baranek", icon = "media-playback-start", dim = false }, "panel: the song")
h.eq({ p.view("desktop").body, p.view("desktop").lines }, { "Kult - Baranek", {} }, "tile: the song")
h.files[LOG] = h.files[LOG] .. " icy-title: Maanam - Kra"
h.tick()
h.eq(p.view("panel").text, "Kult - Baranek", "half a line waits")
h.files[LOG] = h.files[LOG] .. "kowski spleen\n"
h.tick()
h.eq(p.view("panel").text, "Maanam - Krakowski spleen", "the next song")
h.files[LOG] = h.files[LOG] .. " icy-title: caf\xe9\n icy-title: \n"
h.tick()
h.eq(p.view("panel").text, "Radio 357", "no title: the station")
h.files[LOG] = h.files[LOG] .. " icy-title: caf\xe9\n"
h.tick()
h.ok(utf8.len(p.view("panel").text), "a title in another encoding stays valid text")

-- The middle button and the menu change the station; it is remembered.
h.files[LOG] = nil
p.click("middle")
h.eq(url(), "https://stream.nowyswiat.online/mp3", "middle click: the next one plays")
p.menu("7")
h.eq(url(), "https://stream.srg-ssr.ch/srgssr/rsj/aac/192", "menu: the chosen one plays")
h.eq(h.data.station:match("^[^\n]*"), "Radio Swiss Jazz", "remembered")
p.click("left")
h.eq({ h.service, p.view("desktop").lines }, { nil, { "off" } }, "left click: off")
h.tick(3)
h.eq(h.service, nil, "and it stays off")
p.menu("99")
h.eq(h.service, nil, "a menu entry that is not there does nothing")
p.click("middle")
h.eq({ h.service, p.view("desktop").text }, { nil, "Radio Swiss Classic" }, "middle click when off only chooses")
h.eq(h.load().view("desktop").text, "Radio Swiss Classic", "the last station the next time")

-- A station that never played is given up, one that did is tried again.
p = h.load()
p.click("left")
h.tick()
h.service_ends(2)
h.eq(p.view("desktop").lines, { "no connection, trying again" }, "ended: waits")
h.tick()
h.service_ends(2)
h.tick()
h.service_ends(2)
h.eq({ p.view("desktop").lines, h.service }, { { "this station does not answer" }, nil }, "given up after three tries")
h.tick(3)
h.eq(h.service, nil, "and left alone")
p.click("left")
h.tick()
log("AO: [pipewire] 44100Hz stereo\n")
h.tick()
h.eq(p.view("desktop").lines, { "playing" }, "a click tries it anew")
for _ = 1, 6 do
  h.service_ends(0)
  h.tick()
  h.ok(h.service, "it played: started again")
end
h.service_ends(0)
p.click("left")
h.tick(2)
h.eq(h.service, nil, "off while waiting: not started again")
p.click("left")
h.tick()
h.service_ends(127)
h.lang = "pl"
h.eq(p.view("desktop").lines, { "brak programu mpv" }, "no mpv: said so, in Polish")
h.lang = "en"

-- Your own stations: first, a quote is safe, anything but http(s) is refused.
h.data = {}
p = h.load({ stations = "Dom = https://a.example/x?b=1&c='d' | https://b.example:8000/s | Zły = file:///etc/passwd | fip=http://c.example/" })
v = p.view("desktop")
h.eq({ v.menu[1][2], v.menu[2][2], v.menu[3][2], v.menu[4][2], #v.menu },
  { "● Dom", "b.example:8000/s", "fip", "Radio 357", 12 }, "own stations first, each name once")
h.eq(v.menu[12], { "more", "More stations (1/2) →" }, "more than twelve: the last entry shows the next ones")
h.eq(v.lines[2], "the pasted link is not an http(s):// address", "a wrong link is said on the tile")
h.eq(#h.logs > 0 and h.logs[#h.logs], "not a station: Zły = file:///etc/passwd", "a file is not a station")
p.click("left")
h.tick()
h.ok(h.service:find([[-- 'https://a.example/x?b=1&c='\''d'\''' >>]], 1, true), "the address is quoted for sh")

-- A language and a genre: radio-browser.info; what plays stays.
local SEARCH = "https://all.api.radio-browser.info/json/stations/search?limit=60&order=clickcount&reverse=true&hidebroken=true"
h.data = {}
h.urls[SEARCH .. "&language=english&tag=hip%20hop"] = [=[[
  {"name":" Bassdrive\t","url_resolved":"http://bass.example/1"},
  {"name":"BASSDRIVE","url_resolved":"http://bass.example/2"},
  {"name":"Bad","url_resolved":"javascript:1"},
  {"name":"Kool","url_resolved":"https://kool.example/"}]]=]
p = h.load({ language = "english", genre = "hip hop" })
h.tick()
v = p.view("desktop")
h.eq(v.menu, { { "1", "● Bassdrive" }, { "2", "Kool" } }, "found stations, each name once")
p = h.load({ language = "english", genre = "hip hop" })
p.click("left")
h.tick()
h.eq({ p.view("desktop").text, #p.view("desktop").menu }, { "Radio 357", 3 }, "the one already playing stays")
h.data = {}
h.urls[SEARCH .. "&tag=xyzzy"] = "[]"
p = h.load({ genre = "xyzzy" })
h.tick()
h.eq({ p.view("desktop").text, p.view("desktop").lines[2] }, { "Radio 357", "no such stations, the usual list stays" }, "nothing found")
p = h.load({ language = "polish" })
h.tick()
h.eq(#p.view("desktop").menu, 12, "offline: the usual list")
h.urls[SEARCH .. "&language=polish"] = [=[[{"name":"RMF FM","url_resolved":"http://rmf.example/"}]]=]
h.tick()
h.tick()
h.eq(p.view("desktop").text, "RMF FM", "asked again later")

-- A long list: eleven at a time, the last entry shows the next ones, round and round.
local many = {}
for i = 1, 25 do many[i] = ('{"name":"S%d","url_resolved":"https://s.example/%d"}'):format(i, i) end
many[26] = '{"name":"S1 again","url_resolved":"https://s.example/1"}'
h.data = {}
h.urls[SEARCH .. "&language=german"] = "[" .. table.concat(many, ",") .. "]"
p = h.load({ language = "german" })
h.tick()
local function keys()
  local m = p.view("desktop").menu
  return { #m, m[1][1], m[#m][2] }
end
h.eq(keys(), { 12, "1", "More stations (1/3) →" }, "the first page")
p.menu("more")
h.eq({ keys(), h.service }, { { 12, "12", "More stations (2/3) →" }, nil }, "the second page, nothing plays")
p.menu("more")
h.eq(keys(), { 4, "23", "More stations (3/3) →" }, "the last page: each address once")
p.menu("more")
h.eq(keys()[2], "1", "and the first again")
p.menu("more")
p.menu("14")
h.eq({ p.view("desktop").text, keys()[2] }, { "S14", "12" }, "a station of the second page, which stays open")
h.tick()
h.eq(url(), "https://s.example/14", "it plays")
p = h.load({ language = "german" })
h.tick()
h.eq({ p.view("desktop").text, keys()[2] }, { "S14", "12" }, "the next time: the same station and its page")

-- A link pasted alone is chosen at once, also with a found list; later choices stay.
local LINK = { language = "german", stations = " https://user:pw@radio.example/live/jazz.mp3?token=abc " }
p = h.load(LINK)
h.tick()
h.eq(p.view("desktop").text, "radio.example/live/jazz.mp3", "a pasted link: chosen, its name without password and token")
p.click("left")
h.tick()
h.eq(url(), "https://user:pw@radio.example/live/jazz.mp3?token=abc", "the whole link plays")
p.menu("3")
p = h.load(LINK)
h.tick()
h.eq(p.view("desktop").text, "S2", "the same link again does not take over")
p = h.load({ stations = "www.example.com" })
h.eq({ p.view("desktop").text, p.view("desktop").lines[2] }, { "Radio 357", "the pasted link is not an http(s):// address" }, "not a link")

-- A station chosen in the settings; each choice of plugin.toml is a station with an address.
h.data = {}
h.files[LOG] = nil
p = h.load({ station = "TOK FM" })
h.eq({ p.view("desktop").text, h.service }, { "TOK FM", nil }, "chosen in the settings: silent until a click")
p.click("left")
h.tick()
h.eq(url(), "https://radiostream.pl/tuba10-1.mp3", "it plays")
p = h.load({ station = "RMF FM" })
h.tick()
h.eq(url(), "https://rs101-krk.rmfstream.pl/rmf_fm", "another one chosen while it plays: goes on with that")
p = h.load({ station = "RMF FM", volume = 30 })
h.tick()
h.ok(url() and h.service:find("--volume=30", 1, true), "another volume while it plays: goes on")
p = h.load({ station = "RMF FM", volume = 30 })
h.tick()
h.eq(h.service, nil, "a new session with the same settings: silent, although it was on")
p = h.load({ station = "RMF FM", volume = 40 })
h.tick()
h.eq(h.service, nil, "and a later change starts nothing")
p.menu("2")
h.eq(h.load({ station = "RMF FM", volume = 40 }).view("desktop").text, "Radio 357", "a later pick from the menu stays")
-- One found by a search stays on too, before the search has answered.
h.data = {}
p = h.load({ language = "german" })
h.tick()
p.menu("5")
p = h.load({ language = "german", volume = 10 })
h.eq(p.view("desktop").text, "S5", "a found station goes on after a change")
h.tick()
h.eq({ url(), #p.view("desktop").menu }, { "https://s.example/5", 12 }, "with its address")
-- Titles as a display would show them.
local real_time, now = os.time, 0
local function on_air(name, title)
  h.data = {}
  h.files[LOG] = nil
  p = h.load({ station = name })
  p.click("left")
  h.tick()
  log("AO: [pipewire]\n icy-title: " .. title .. "\n")
  h.tick(3)
  return p.view("desktop").body
end
for _, c in ipairs({
  { "RMF Classic", "STOP_AD_BREAK", nil },
  { "RMF MAXX", "RMF MAXX", nil },
  { "Radio Wnet", "Radio Wnet -  ", nil },
  { "RMF24", "Radio RMF24 - Fakty", "Fakty" },
  { "VOX FM", "VOX FM: Magic System \\u0026 Ahmed \\ud83d- Air", "Magic System & Ahmed - Air" },
  { "Radio 105", "SAYF~BOMBE~~2026~~151~2026-12-30T14:21:54~Radio 105", "SAYF - BOMBE" },
  { "DR P3", "/ Friða - Min", "Friða - Min" },
  { "SWR3", "*** Einfach SWR3", "Einfach SWR3" },
  { "FM4", "FM4ever - Song", "FM4ever - Song" },
}) do h.eq(on_air(c[1], c[2]), c[3], "title: " .. c[2]) end

-- Stations without titles in the stream: their sites, by the time in Poland.
os.time = function(t) return t and real_time(t) or now end
local ZET = "https://rds.eurozet.pl/reader/var/antyradio.json"
local function eurozet(start, duration)
  h.urls[ZET] = ('rdsData({"now":{"title":"Utopia {live}","artist":"Within","startDate":"%s","duration":"%s"}})'):format(start, duration)
end
eurozet("2026-12-30 14:20:22", "2026-12-30 14:20:22")
now = 1798636900 -- 14:21:40 in Poland
h.eq(on_air("Antyradio", ""), "Within - Utopia {live}", "the song from the station's site")
h.eq(p.view("panel").text, "Within - Utopia {live}", "on the panel too")
now = now + 600
h.eq(p.view("desktop").body, nil, "a song long over is not shown")
h.eq(on_air("Antyradio", "Stream - Title"), "Stream - Title", "the stream's own title comes first")
for _, c in ipairs({ -- the last minute before each change of the clock and the first after it
  { "2026-03-29 01:59:00", 1774745940 }, { "2026-03-29 03:00:00", 1774746000 },
  { "2026-10-25 01:59:00", 1792886340 }, { "2026-10-25 03:00:00", 1792893600 },
  { "2028-02-29 12:00:00", 1835434800 }, { "2026-07-01 12:00:00", 1782900000 },
}) do
  eurozet(c[1], "100")
  now = c[2] + 100
  h.eq(on_air("Antyradio", ""), "Within - Utopia {live}", "Polish time " .. c[1])
  now = c[2] + 120
  h.eq(p.view("desktop").body, nil, "and its end " .. c[1])
end
h.urls[ZET] = "<html>"
h.eq(on_air("Antyradio", ""), nil, "an unknown answer changes nothing")
h.urls[ZET] = '{"now":null}'
h.eq(on_air("Antyradio", ""), nil, "nor does an empty one")

now = 1798636900
h.urls["https://front-api.grupazprmedia.pl/music/v2/now_playing/4990/"] = '{"current":{"artists":["Chris Rea"],"name":"On the Beach"}}'
h.urls["https://front-api.grupazprmedia.pl/radios/v1/current_program/sc-aCKr-evLx-Muad/"] = '{"host":"Jan P","name":"Przeboje"}'
h.eq(on_air("Radio Plus", ""), "Chris Rea - On the Beach\nPrzeboje - Jan P", "the song and the programme")
h.urls["https://front-api.grupazprmedia.pl/music/v2/now_playing/4990/"] = '{"current":null}'
h.tick(2)
h.eq(p.view("desktop").body, "Przeboje - Jan P", "between songs: the programme")

h.urls["https://api.podcast.radioagora.pl/api/nowPlayingForMobile"] = [[{"current":[{"start_datetime":"2026-12-30 14:00",
  "end_datetime":"2026-12-30 14:40","name":"Popołudnie","title":"Plany"}],"next":[{"start_datetime":"2026-12-30 14:40",
  "end_datetime":"2026-12-30 15:00","name":"EKG","title":null}]}]]
h.eq(on_air("TOK FM", ""), "Popołudnie - Plany", "TOK FM: the programme")
now = now + 1200
h.eq(p.view("desktop").body, "EKG", "and the next one in time")

now = 1798636900
h.urls["https://apipr.polskieradio.pl/api/mainschedule/?Program=3"] = [[{"Schedule":[
  {"StartHour":"Wed, 30 Dec 2026 14:00:00","StopHour":"Wed, 30 Dec 2026 14:05:00","Title":"Serwis Trójki"},
  {"StartHour":"Wed, 30 Dec 2026 14:05:00","StopHour":"Wed, 30 Dec 2026 15:00:00","Title":"W tonacji Trójki "}]}]]
h.eq(on_air("Polskie Radio Trójka", ""), "W tonacji Trójki", "Polskie Radio: the programme")

local FIP = "https://api.radiofrance.fr/livemeta/live/7/webrf_webradio_player"
h.urls[FIP] = '{"now":{"firstLine":"Rondeaux","secondLine":"Quartetto","songUuid":"x","startTime":1798636800,"endTime":1798637000}}'
h.eq(on_air("FIP", ""), "Quartetto - Rondeaux", "Radio France: the song")
h.urls[FIP] = '{"now":{"firstLine":"Le direct","secondLine":"La radio","songUuid":null,"startTime":null,"endTime":null}}'
now = 1798637100
h.tick(2)
h.eq(p.view("desktop").body, nil, "and nothing between songs")
p.click("left")
h.urls = setmetatable({}, { __index = function(_, u) error("asked while off: " .. u) end })
h.tick(5)
h.urls = {}
os.time = real_time

local toml, count = h.manifest(), 0
for name in toml:match('key = "station"\n.-\n%]'):gmatch('value = "([^"]+)"') do
  h.data = {}
  p = h.load({ station = name })
  if p.view("desktop").menu[1][2] ~= "● " .. name then h.eq(name, nil, "a choice without an address") end
  count = count + 1
end
h.ok(count > 90, "every choice has an address")
