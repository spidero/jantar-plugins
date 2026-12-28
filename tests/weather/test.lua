local h = ...
local GEO = "https://geocoding-api.open-meteo.com/v1/search?name=Krak%C3%B3w&count=1&language=pl&format=json"
local FORECAST = "https://api.open-meteo.com/v1/forecast?latitude=50.0614&longitude=19.9366"
  .. "&current=temperature_2m,weather_code,wind_speed_10m,is_day"
  .. "&daily=weather_code,temperature_2m_max,temperature_2m_min&timezone=auto&forecast_days=2"

-- The default city is Cisna: looked up as soon as the plugin starts.
h.urls["https://geocoding-api.open-meteo.com/v1/search?name=Cisna&count=1&language=en&format=json"] = "{}"
local p = h.load()
h.tick(1)
h.eq(p.view("desktop").lines, { "City not found" }, "default city: Cisna looked up")

-- The city cleared: a hint on the tile, nothing on the panel.
p = h.load({ city = "" })
h.eq(p.view("panel"), nil, "no city: not on the panel")
h.eq(p.view("desktop").lines, { "Type a city in the plugin's settings" }, "no city: a hint on the tile")

-- Kraków, in Polish: the name looked up (encoded), then the forecast (recorded at night, overcast).
h.lang = "pl"
h.files_from("geo", "geocode.json")
h.files_from("forecast", "forecast.json")
h.urls[GEO] = h.files.geo
h.urls[FORECAST] = h.files.forecast
p = h.load({ city = " Kraków " })
h.tick(2)
h.eq(p.view("panel"), { text = "0°", icon = "weather-overcast", dim = false }, "panel: temperature and an icon")
h.eq(p.view("desktop"), {
  title = "Kraków",
  text = "0°C",
  icon = "weather-overcast",
  dim = false,
  lines = { "Pochmurno", "Wiatr 15 km/h", "Jutro: Śnieg, 2° / -2°" },
}, "tile: now and tomorrow")

-- The connection drops: the last forecast stays, faded, with a note.
h.urls[FORECAST] = nil
h.tick(2)
local tile = p.view("desktop")
h.eq(tile.text, "0°C", "offline: the last forecast stays")
h.ok(tile.dim, "offline: faded")
h.eq(tile.lines[4], "Brak połączenia z Open-Meteo", "offline: a note")
h.urls[FORECAST] = h.files.forecast
h.tick(2)
h.eq(p.view("desktop").dim, false, "back online")

-- A city that does not exist.
h.lang = "en"
h.urls["https://geocoding-api.open-meteo.com/v1/search?name=Nowhere&count=1&language=en&format=json"] =
  '{"generationtime_ms":0.2}'
p = h.load({ city = "Nowhere" })
h.tick()
h.eq(p.view("desktop").lines, { "City not found" }, "an unknown city")
h.eq(p.view("panel"), nil, "an unknown city: not on the panel")

-- Fahrenheit asks for °F and mph.
h.lang = "pl"
h.urls[FORECAST .. "&temperature_unit=fahrenheit&wind_speed_unit=mph"] =
  h.files.forecast:gsub('"temperature_2m":%-0.1', '"temperature_2m":31.8')
p = h.load({ city = "Kraków", unit = "f" })
h.tick(2)
h.eq(p.view("desktop").text, "32°F", "Fahrenheit")

-- city = "auto": the city by the internet address, its name in the user's language, the
-- forecast for its coordinates. (Another city of that name is far away.)
local GEOJS = "https://get.geojs.io/v1/ip/geo.json"
local function search(name)
  return "https://geocoding-api.open-meteo.com/v1/search?name=" .. name .. "&count=10&language=pl&format=json"
end
local function forecast_at(lat, lon)
  return (FORECAST:gsub("50%.0614", lat):gsub("19%.9366", lon))
end
h.urls[GEOJS] = '{"city":"Krakow","latitude":"50.0600","longitude":"19.9400","country":"Poland"}'
h.urls[search("Krakow")] = '{"results":[{"name":"Krakow","latitude":44.76,"longitude":-88.25},'
  .. '{"name":"Kraków","latitude":50.06143,"longitude":19.93658}]}'
h.urls[forecast_at("50.0600", "19.9400")] = h.files.forecast
p = h.load({ city = "auto" })
h.tick(3)
h.eq(p.view("desktop").title, "Kraków", "auto: the city by the internet address")
h.eq(p.view("desktop").text, "0°C", "auto: its weather")

-- GeoJS does not know the city: Warsaw, and it is asked again soon.
h.urls[GEOJS] = '{"country":"Poland","latitude":"52.2","longitude":"21.0"}'
h.urls[search("Warsaw")] = '{"results":[{"name":"Warszawa","latitude":52.22977,"longitude":21.01178}]}'
h.urls[forecast_at("52.2298", "21.0118")] = h.files.forecast
p = h.load({ city = "Auto" })
h.tick(3)
h.eq(p.view("desktop").title, "Warszawa", "auto, no city: Warsaw")
h.urls[GEOJS] = '{"city":"Krakow","latitude":"50.0600","longitude":"19.9400"}'
h.tick(4)
h.eq(p.view("desktop").title, "Kraków", "auto: found at the next try")

-- Offline at first (a live system before its Wi-Fi): a note, then the city.
local saved = h.urls
h.urls = {}
p = h.load({ city = "auto" })
h.tick(3)
h.eq(p.view("desktop").lines, { "Brak połączenia z Open-Meteo" }, "auto, offline: a note")
h.urls = saved
h.tick(4)
h.eq(p.view("desktop").title, "Kraków", "auto: back online")
