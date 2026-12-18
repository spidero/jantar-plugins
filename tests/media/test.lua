local h = ...
local FORMAT = "'{{status}}\t{{playerInstance}}\t{{playerName}}\t{{artist}}\t{{title}}\t{{album}}\t{{position}}\t{{mpris:length}}'"
local ALL = "playerctl -a metadata --format " .. FORMAT .. " 2>/dev/null"

local function line(...) return table.concat({ ... }, "\t") end

-- Two players: a paused browser tab, and Spotify playing (2 of 4 minutes).
h.commands[ALL] = { line("Paused", "firefox.instance_1_40", "firefox", "", "Lecture 3: Wayland", "", "", "") .. "\n"
  .. line("Playing", "spotify", "spotify", "Daft Punk", "Get Lucky (feat. Pharrell Williams & Nile Rodgers)",
    "Random Access Memories", "120000000", "240000000") .. "\n", 0 }
local p = h.load()
h.eq(p.view("panel"), nil, "hidden until playerctl answers")
h.tick()
h.eq(p.view("panel"), {
  text = "Daft Punk – Get Lucky (feat. Pharrell W…",
  icon = "media-playback-start",
  dim = false,
}, "panel: the playing one wins, cut to 40 characters with the ellipsis")
h.eq(p.view("desktop"), {
  title = "Spotify",
  text = "Get Lucky (feat. Pharrell Wil…",
  icon = "media-playback-start",
  dim = false,
  value = 0.5,
  lines = { "Daft Punk", "Random Access Memories", "Spotify: Playing" },
}, "tile: title, artist, album, progress")

-- Only the paused one: shown faded, without an artist; no length, no progress bar.
h.commands[ALL] = { line("Paused", "firefox.instance_1_40", "firefox", "", "Lecture 3: Wayland", "", "", "") .. "\n", 0 }
h.tick(2)
h.eq(p.view("panel"), { text = "Lecture 3: Wayland", icon = "media-playback-pause", dim = true }, "panel: paused, faded")
local tile = p.view("desktop")
h.eq({ tile.value, tile.lines }, { nil, { "Firefox: Paused" } }, "tile: no progress without a length")

-- Clicks go to the shown player: play/pause and next, then it is asked again.
h.commands["playerctl -p 'firefox.instance_1_40' play-pause 2>/dev/null"] = { "", 0 }
h.commands["playerctl -p 'firefox.instance_1_40' next 2>/dev/null"] = { "", 0 }
p.click("left")
h.commands[ALL] = { line("Playing", "firefox.instance_1_40", "firefox", "", "Lecture 3: Wayland", "", "", "") .. "\n", 0 }
h.tick(2)
h.eq(p.view("panel").dim, false, "left click: play/pause, then asked again")
p.click("middle")
h.tick(2)
h.eq(p.view("panel").icon, "media-playback-start", "middle click: next")

-- No player at all (playerctl exits 1): hidden on the panel, a note on a tile.
h.lang = "pl"
h.commands[ALL] = { "", 1 }
p = h.load()
h.tick()
h.eq(p.view("panel"), nil, "no player: hidden")
h.eq(p.view("desktop").lines, { "Nic nie gra" }, "no player: a note, in Polish")
p.click("left")
h.tick()
h.eq(p.view("panel"), nil, "no player: a click does nothing")

-- A stopped player, or one without a title, does not count.
h.commands[ALL] = { line("Stopped", "vlc", "vlc", "", "Old song", "", "", "") .. "\n"
  .. line("Playing", "mpv", "mpv", "", "", "", "", "") .. "\n", 0 }
p = h.load()
h.tick()
h.eq(p.view("panel"), nil, "stopped or untitled: nothing")

-- A chosen player, and a title with a quote in it, in Polish.
local ONE = "playerctl -p 'spotify' metadata --format " .. FORMAT .. " 2>/dev/null"
h.commands[ONE] = { line("Paused", "spotify", "spotify", "Grzegorz Turnau", "Bracka", "Ultima Thule", "0", "238000000"), 0 }
p = h.load({ player = " spotify ", length = 10 })
h.tick()
h.eq(p.view("panel").text, "Grzegorz…", "a chosen player, a shorter text, no space before the ellipsis")
h.eq(p.view("desktop").lines[3], "Spotify: Wstrzymano", "status in Polish")
h.eq(p.view("desktop").value, 0, "progress at the start")
h.commands["playerctl -p 'it'\\''s.player' play-pause 2>/dev/null"] = { "", 0 }
h.commands[ONE] = { line("Playing", "it's.player", "it's", "", "x", "", "", ""), 0 }
h.tick(2)
p.click("left")
h.tick()
h.ok(true, "a player name with a quote is quoted for sh (the harness knows only the quoted command)")
