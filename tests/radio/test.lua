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
h.eq(p.view("desktop").lines, { "Kult - Baranek" }, "tile: the song")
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
h.eq(h.data.station, "Radio Swiss Jazz", "remembered")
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
  { "● Dom", "b.example", "fip", "Radio 357", 12 }, "own stations first, each name once")
h.eq(#h.logs > 0 and h.logs[#h.logs], "not a station: Zły = file:///etc/passwd", "a file is not a station")
p.click("left")
h.tick()
h.ok(h.service:find([[-- 'https://a.example/x?b=1&c='\''d'\''' >>]], 1, true), "the address is quoted for sh")

-- A country and a genre: radio-browser.info; what plays stays.
local SEARCH = "https://all.api.radio-browser.info/json/stations/search?limit=40&order=clickcount&reverse=true&hidebroken=true"
h.data = {}
h.urls[SEARCH .. "&countrycode=GB&tag=drum%20and%20bass"] = [=[[
  {"name":" Bassdrive\t","url_resolved":"http://bass.example/1"},
  {"name":"BASSDRIVE","url_resolved":"http://bass.example/2"},
  {"name":"Bad","url_resolved":"javascript:1"},
  {"name":"Kool","url_resolved":"https://kool.example/"}]]=]
p = h.load({ country = "uk", genre = "Drum and Bass" })
h.tick()
v = p.view("desktop")
h.eq(v.menu, { { "1", "● Bassdrive" }, { "2", "Kool" } }, "found stations, each name once")
p = h.load({ country = "uk", genre = "Drum and Bass" })
p.click("left")
h.tick()
h.eq({ p.view("desktop").text, #p.view("desktop").menu }, { "Radio 357", 3 }, "the one already playing stays")
h.data = {}
h.urls[SEARCH .. "&tag=xyzzy"] = "[]"
p = h.load({ genre = "xyzzy" })
h.tick()
h.eq({ p.view("desktop").text, p.view("desktop").lines[2] }, { "Radio 357", "no such stations, the usual list stays" }, "nothing found")
p = h.load({ country = "PL" })
h.tick()
h.eq(#p.view("desktop").menu, 12, "offline: the usual list")
h.urls[SEARCH .. "&countrycode=PL"] = [=[[{"name":"RMF FM","url_resolved":"http://rmf.example/"}]]=]
h.tick()
h.tick()
h.eq(p.view("desktop").text, "RMF FM", "asked again later")
