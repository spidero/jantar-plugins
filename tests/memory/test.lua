local h = ...

-- Half of 16 GB in use, 1 GB of swap.
h.files_from("/proc/meminfo", "meminfo")
local p = h.load()
h.eq(p.view("panel"), { text = "RAM 50%", value = 0.5 }, "panel: percent and a bar")
local tile = p.view("desktop")
h.eq(tile.text, "50%", "tile: percent")
h.eq(tile.lines, { "7.8 GB of 15.5 GB", "Swap: 1.0 GB" }, "tile: amounts and swap")
h.eq(#tile.graph, 1, "tile: one point on the chart")
h.tick(3)
h.eq(#p.view("desktop").graph, 4, "a point on every tick")

-- Gigabytes, a chart on the panel, Polish.
h.lang = "pl"
p = h.load({ show = "size", graph = true })
local v = p.view("panel")
h.eq(v.text, "RAM 7.8 GB", "panel: gigabytes")
h.ok(v.graph and v.value == nil, "panel: a chart instead of a bar")
h.eq(p.view("desktop").lines[1], "7.8 GB z 15.5 GB", "tile: in Polish")

-- An old kernel without MemAvailable, no swap.
h.lang = "en"
h.files_from("/proc/meminfo", "meminfo-old")
p = h.load()
h.eq(p.view("panel").text, "RAM 50%", "without MemAvailable: free + buffers + cache")
h.eq(#p.view("desktop").lines, 1, "no swap line without swap")

-- The chart keeps about 10 minutes.
p = h.load({ interval = 60 })
h.tick(30)
h.eq(#p.view("desktop").graph, 10, "at most 10 points at 60 s")

-- No /proc/meminfo: hidden.
h.files["/proc/meminfo"] = nil
p = h.load()
h.eq(p.view("panel"), nil, "hidden without /proc/meminfo")
