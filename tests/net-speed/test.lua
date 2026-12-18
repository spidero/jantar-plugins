local h = ...

-- Recorded on a laptop on Wi-Fi (wlp2s0 has the default route), with docker0 and virbr0 idle.
h.files_from("/proc/net/route", "route")
h.files_from("/proc/net/dev", "dev")
local first = h.files["/proc/net/dev"]
-- wlp2s0 two seconds later: 2.5 MB more received, 80 kB more sent.
local second = first:gsub("(wlp2s0:%s*)(%d+)((%s+%d+)(%s+%d+)(%s+%d+)(%s+%d+)(%s+%d+)(%s+%d+)(%s+%d+)%s+)(%d+)",
  function(head, rx, middle, _, _, _, _, _, _, _, tx)
    return head .. (tonumber(rx) + 2500000) .. middle .. (tonumber(tx) + 80000)
  end)
h.ok(second ~= first, "fixture: the counters changed")

local p = h.load()
h.eq(p.view("panel"), nil, "hidden until there are two readings")
h.files["/proc/net/dev"] = second
h.tick()
h.eq(p.view("panel"), { text = "↓ 1.2 MB/s  ↑ 40 kB/s" }, "panel: down and up")
local tile = p.view("desktop")
h.eq(tile.title, "wlp2s0", "tile: the default route's interface")
h.eq(tile.text, "↓ 1.2 MB/s", "tile: download")
h.eq(tile.lines, { "↑ 40 kB/s", "Received: 2.7 GB", "Sent: 86 MB" }, "tile: upload and totals")
h.eq(tile.graph, { 1 }, "tile: the chart is scaled to its highest point")

-- Nothing moves: zero, and the chart keeps its scale.
h.tick()
h.eq(p.view("panel").text, "↓ 0 B/s  ↑ 0 B/s", "idle: zero")
h.eq(p.view("desktop").graph, { 1, 0 }, "idle: a point at zero")

-- Bits, in Polish, a chart on the panel.
h.lang = "pl"
h.files["/proc/net/dev"] = first
p = h.load({ unit = "bits", graph = true })
h.files["/proc/net/dev"] = second
h.tick()
local v = p.view("panel")
h.eq(v.text, "↓ 10 Mbit/s  ↑ 320 kbit/s", "bits: megabits")
h.ok(v.graph and #v.graph == 1, "panel: a chart")
h.eq(p.view("desktop").lines[2], "Pobrano: 2.7 GB", "tile: in Polish")

-- French writes bytes as octets.
h.lang = "fr"
h.files["/proc/net/dev"] = first
p = h.load()
h.files["/proc/net/dev"] = second
h.tick()
h.eq(p.view("panel").text, "↓ 1.2 Mo/s  ↑ 40 ko/s", "French: octets")

-- A chosen interface.
h.lang = "en"
h.files["/proc/net/dev"] = first
p = h.load({ interface = "lo" })
h.tick()
h.eq(p.view("desktop").title, "lo", "a chosen interface")
h.eq(p.view("desktop").lines[2], "Received: 725 kB", "the chosen interface's totals")

-- An interface that does not exist: hidden.
p = h.load({ interface = "eth9" })
h.tick()
h.eq(p.view("panel"), nil, "an unknown interface: hidden")

-- No default route (offline): every real interface, without lo, docker0 and virbr0.
h.files["/proc/net/route"] = "Iface\tDestination\tGateway\tFlags\n"
h.files["/proc/net/dev"] = first
p = h.load()
h.files["/proc/net/dev"] = second
h.tick()
local tile2 = p.view("desktop")
h.eq(tile2.title, "all", "no default route: all interfaces")
h.eq(tile2.text, "↓ 1.2 MB/s", "no default route: virtual ones left out")

-- A counter reset (a driver reloaded) gives no bogus spike.
h.files_from("/proc/net/route", "route")
h.files["/proc/net/dev"] = second
p = h.load()
h.files["/proc/net/dev"] = first
h.tick()
h.eq(p.view("panel"), nil, "counter reset: no reading yet")
h.files["/proc/net/dev"] = second
h.tick()
h.eq(p.view("panel").text, "↓ 1.2 MB/s  ↑ 40 kB/s", "counter reset: back after the next reading")

-- The chart keeps at most 120 points, about 10 minutes at 5 s.
h.files["/proc/net/dev"] = first
p = h.load({ interval = 5 })
h.tick(130)
h.eq(#p.view("desktop").graph, 120, "at most 120 points")

-- No /proc/net/dev: hidden.
h.files["/proc/net/dev"] = nil
p = h.load()
h.tick()
h.eq(p.view("panel"), nil, "hidden without /proc/net/dev")
