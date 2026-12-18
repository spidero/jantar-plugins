local h = ...
local URL = "https://api.nbp.pl/api/exchangerates/tables/A/last/2/?format=json"

-- Recorded from NBP: tables 245/A (17 December 2026) and 246/A (18 December 2026).
h.files_from("nbp", "nbp.json")
h.urls[URL] = h.files.nbp

-- The default currencies, in Polish: decimal commas.
h.lang = "pl"
local p = h.load()
h.eq(p.view("panel"), nil, "hidden until NBP answers")
h.tick()
h.eq(p.view("panel"), { text = "EUR 4,45  USD 4,15", dim = false }, "panel: the first two")
h.eq(p.view("desktop"), {
  title = "NBP",
  text = "EUR 4,4470",
  dim = false,
  lines = {
    "EUR -0,0034",
    "USD 4,1458  -0,0129",
    "CHF 4,7825  -0,0029",
    "Tabela 246/A/NBP/2026 z 2026-12-18",
  },
}, "tile: rates and changes since the day before")

-- Other currencies, in English: decimal points; cheap ones with 6 decimals; unknown codes skipped.
h.lang = "en"
p = h.load({ currencies = "huf,nok XYZ;GBP" })
h.tick()
h.eq(p.view("panel").text, "HUF 0.0121  NOK 0.4146", "panel: rates below 1 zł keep 4 decimals")
h.eq(p.view("desktop").text, "HUF 0.012150", "tile: 6 decimals below 0.1 zł")
h.eq(p.view("desktop").lines, {
  "HUF -0.000002",
  "NOK 0.4146  +0.0015",
  "GBP 5.3045  -0.0113",
  "Table 246/A/NBP/2026 of 2026-12-18",
}, "tile: lower case and odd separators work, XYZ skipped")

-- Only one table (the first day of the year): no change shown.
h.urls[URL] = "[" .. h.files.nbp:match("^%[(.-%}%]%}),") .. "]"
p = h.load({ currencies = "EUR" })
h.tick()
h.eq(p.view("desktop").lines, { "Table 245/A/NBP/2026 of 2026-12-17" }, "one table: no change")

-- Offline: the last rates stay, faded, with a note; a left click tries again.
h.urls[URL] = h.files.nbp
p = h.load()
h.tick()
h.urls[URL] = nil
p.click("left")
h.tick()
local tile = p.view("desktop")
h.eq({ tile.text, tile.dim, tile.lines[#tile.lines] }, { "EUR 4.4470", true, "Cannot reach NBP" }, "offline: kept, faded")
h.eq(p.view("panel").dim, true, "offline: faded on the panel")
h.urls[URL] = h.files.nbp
h.tick(2)
h.eq(p.view("panel").dim, false, "back online")

-- Only unknown codes, or none: a note on the tile, nothing on the panel.
p = h.load({ currencies = "XYZ" })
h.tick()
h.eq({ p.view("panel"), p.view("desktop").lines }, { nil, { "No such currencies in NBP's table A" } }, "unknown codes")
p = h.load({ currencies = "" })
h.eq(p.view("desktop").lines, { "No such currencies in NBP's table A" }, "no codes: no request")

-- Many currencies: at most 8 lines on the tile, the table's line always there.
p = h.load({ currencies = "EUR USD CHF GBP NOK SEK DKK CZK JPY" })
h.tick()
local lines = p.view("desktop").lines
h.eq({ #lines, lines[#lines] }, { 7, "Table 246/A/NBP/2026 of 2026-12-18" }, "many: the table's line kept")
