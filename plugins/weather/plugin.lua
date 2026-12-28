-- The weather now and tomorrow, from Open-Meteo (https://open-meteo.com, no key needed):
-- the city's name is looked up once, then the forecast every `interval` minutes.
-- A left click refreshes it.
-- With city = "auto" the city is estimated from this computer's internet address, by GeoJS
-- (https://www.geojs.io, no key needed); Warsaw when that fails. Only "auto" asks GeoJS.
-- [plugins.weather] city = "Kraków"
--                   city = "auto"    (from the internet address)
--                   unit = "c"       ("c": °C and km/h, "f": °F and mph)
--                   interval = 30    (minutes, 15-180)
local p = {}
local city, unit, every = "", "c", 30 * 60
local place = nil  -- { lat, lon, name }
local auto = false -- city = "auto"
local misses = 0   -- times GeoJS did not say where we are
local WARSAW = { city = "Warsaw", latitude = 52.2298, longitude = 21.0118 }
local now = nil    -- { temp, code, wind, day, tomorrow = { code, high, low } }
local problem = nil -- "nocity", "notfound" or "offline"
local generation = 0 -- answers to an older request are dropped

-- WMO weather codes in groups: an icon (day, night) and a word.
local GROUPS = {
  clear = { "weather-clear", "weather-clear-night" },
  few = { "weather-few-clouds", "weather-few-clouds-night" },
  cloudy = { "weather-overcast", "weather-overcast" },
  fog = { "weather-fog", "weather-fog" },
  drizzle = { "weather-showers-scattered", "weather-showers-scattered" },
  rain = { "weather-showers", "weather-showers" },
  snow = { "weather-snow", "weather-snow" },
  storm = { "weather-storm", "weather-storm" },
}

local function group(code)
  if code == 0 then return "clear"
  elseif code == 1 or code == 2 then return "few"
  elseif code == 3 then return "cloudy"
  elseif code == 45 or code == 48 then return "fog"
  elseif code >= 51 and code <= 57 then return "drizzle"
  elseif (code >= 61 and code <= 67) or (code >= 80 and code <= 82) then return "rain"
  elseif (code >= 71 and code <= 77) or code == 85 or code == 86 then return "snow"
  elseif code >= 95 then return "storm"
  end
  return "cloudy"
end

local words = {
  pl = { clear = "Bezchmurnie", few = "Częściowe zachmurzenie", cloudy = "Pochmurno", fog = "Mgła",
         drizzle = "Mżawka", rain = "Deszcz", snow = "Śnieg", storm = "Burza", wind = "Wiatr",
         tomorrow = "Jutro", nocity = "Wpisz miasto w ustawieniach pluginu",
         notfound = "Nie znaleziono miasta", offline = "Brak połączenia z Open-Meteo" },
  en = { clear = "Clear", few = "Partly cloudy", cloudy = "Cloudy", fog = "Fog", drizzle = "Drizzle",
         rain = "Rain", snow = "Snow", storm = "Thunderstorm", wind = "Wind", tomorrow = "Tomorrow",
         nocity = "Type a city in the plugin's settings", notfound = "City not found",
         offline = "Cannot reach Open-Meteo" },
  de = { clear = "Klar", few = "Teilweise bewölkt", cloudy = "Bewölkt", fog = "Nebel", drizzle = "Nieselregen",
         rain = "Regen", snow = "Schnee", storm = "Gewitter", wind = "Wind", tomorrow = "Morgen",
         nocity = "Geben Sie in den Plugin-Einstellungen eine Stadt ein", notfound = "Stadt nicht gefunden",
         offline = "Open-Meteo nicht erreichbar" },
  es = { clear = "Despejado", few = "Parcialmente nublado", cloudy = "Nublado", fog = "Niebla",
         drizzle = "Llovizna", rain = "Lluvia", snow = "Nieve", storm = "Tormenta", wind = "Viento",
         tomorrow = "Mañana", nocity = "Escriba una ciudad en los ajustes del complemento",
         notfound = "Ciudad no encontrada", offline = "No se puede conectar con Open-Meteo" },
  lt = { clear = "Giedra", few = "Mažai debesuota", cloudy = "Debesuota", fog = "Rūkas", drizzle = "Dulksna",
         rain = "Lietus", snow = "Sniegas", storm = "Perkūnija", wind = "Vėjas", tomorrow = "Rytoj",
         nocity = "Įrašykite miestą papildinio nustatymuose", notfound = "Miestas nerastas",
         offline = "Nepavyksta prisijungti prie Open-Meteo" },
  lv = { clear = "Skaidrs", few = "Daļēji mākoņains", cloudy = "Mākoņains", fog = "Migla", drizzle = "Smidzina",
         rain = "Lietus", snow = "Sniegs", storm = "Pērkona negaiss", wind = "Vējš", tomorrow = "Rīt",
         nocity = "Ierakstiet pilsētu spraudņa iestatījumos", notfound = "Pilsēta nav atrasta",
         offline = "Nevar sazināties ar Open-Meteo" },
  et = { clear = "Selge", few = "Vahelduv pilvisus", cloudy = "Pilves", fog = "Udu", drizzle = "Uduvihm",
         rain = "Vihm", snow = "Lumi", storm = "Äike", wind = "Tuul", tomorrow = "Homme",
         nocity = "Sisesta linn pistikprogrammi seadetes", notfound = "Linna ei leitud",
         offline = "Open-Meteoga ei saa ühendust" },
  nb = { clear = "Klart", few = "Delvis skyet", cloudy = "Skyet", fog = "Tåke", drizzle = "Yr", rain = "Regn",
         snow = "Snø", storm = "Torden", wind = "Vind", tomorrow = "I morgen",
         nocity = "Skriv inn en by i innstillingene for tillegget", notfound = "Fant ikke byen",
         offline = "Får ikke kontakt med Open-Meteo" },
  fr = { clear = "Dégagé", few = "Partiellement nuageux", cloudy = "Nuageux", fog = "Brouillard", drizzle = "Bruine",
         rain = "Pluie", snow = "Neige", storm = "Orage", wind = "Vent", tomorrow = "Demain",
         nocity = "Saisissez une ville dans les paramètres du plugin", notfound = "Ville introuvable",
         offline = "Impossible de joindre Open-Meteo" },
}
local w = words.en

local function encode(s)
  return (s:gsub("[^%w%-_.~]", function(c) return string.format("%%%02X", c:byte()) end))
end

local function degrees(t)
  return string.format("%d°", math.floor(t + 0.5))
end

local forecast

local function schedule(seconds)
  local mine = generation
  jantar.timer(seconds, function()
    if mine == generation then forecast() end
  end)
end

-- The estimated place's name in the user's language: the city of that name near it, else
-- the name as it came.
local function name_place(at, mine)
  local lat, lon = tonumber(at.latitude), tonumber(at.longitude)
  local url = "https://geocoding-api.open-meteo.com/v1/search?name=" .. encode(at.city)
    .. "&count=10&language=" .. jantar.lang() .. "&format=json"
  jantar.fetch(url, function(body)
    if mine ~= generation then return end
    local data = body and jantar.json(body)
    place = { lat = lat, lon = lon, name = at.city }
    for _, r in ipairs(data and data.results or {}) do
      local y, x = tonumber(r.latitude), tonumber(r.longitude)
      if y and x and math.abs(y - lat) < 0.5 and math.abs(x - lon) < 0.5 then
        place.name = r.name or at.city
        break
      end
    end
    forecast()
  end)
end

local function locate()
  generation = generation + 1
  local mine = generation
  jantar.fetch("https://get.geojs.io/v1/ip/geo.json", function(body)
    if mine ~= generation then return end
    local at = body and jantar.json(body)
    if type(at) == "table" and type(at.city) == "string" and at.city ~= ""
      and tonumber(at.latitude) and tonumber(at.longitude) then
      misses = 0
    else
      at = WARSAW
      misses = misses + 1
    end
    name_place(at, mine)
  end)
end

local function geocode()
  if auto then return locate() end
  generation = generation + 1
  local mine = generation
  local url = "https://geocoding-api.open-meteo.com/v1/search?name=" .. encode(city)
    .. "&count=1&language=" .. jantar.lang() .. "&format=json"
  jantar.fetch(url, function(body)
    if mine ~= generation then return end
    local data = body and jantar.json(body)
    if not data then
      problem = "offline"
      -- Try again in 5 minutes (geocode() bumps the generation, so the timer is checked here).
      jantar.timer(300, function()
        if mine == generation then geocode() end
      end)
      return
    end
    local r = data.results and data.results[1]
    if not (r and tonumber(r.latitude) and tonumber(r.longitude)) then
      problem = "notfound"
      return
    end
    place = { lat = r.latitude, lon = r.longitude, name = r.name or city }
    forecast()
  end)
end

function forecast()
  if not place then return geocode() end
  local mine = generation
  local url = string.format(
    "https://api.open-meteo.com/v1/forecast?latitude=%.4f&longitude=%.4f"
      .. "&current=temperature_2m,weather_code,wind_speed_10m,is_day"
      .. "&daily=weather_code,temperature_2m_max,temperature_2m_min&timezone=auto&forecast_days=2%s",
    place.lat, place.lon, unit == "f" and "&temperature_unit=fahrenheit&wind_speed_unit=mph" or "")
  jantar.fetch(url, function(body)
    if mine ~= generation then return end
    local data = body and jantar.json(body)
    local c = data and data.current
    if c and tonumber(c.temperature_2m) then
      local d = data.daily or {}
      local function day(list) return list and tonumber(list[2]) end
      now = {
        name = place.name,
        temp = c.temperature_2m,
        code = tonumber(c.weather_code) or 3,
        wind = tonumber(c.wind_speed_10m),
        day = c.is_day ~= 0,
        tomorrow = day(d.temperature_2m_max) and {
          code = day(d.weather_code) or 3,
          high = day(d.temperature_2m_max),
          low = day(d.temperature_2m_min) or day(d.temperature_2m_max),
        },
      }
      problem = nil
      if misses > 0 and misses < 5 then
        -- Warsaw for now: the network may have just come up, so ask again soon.
        place = nil
        schedule(60)
      else
        schedule(every)
      end
    else
      -- Keep the last forecast, try again sooner.
      problem = "offline"
      if auto and not now then
        -- Not online yet (a live system before its Wi-Fi is chosen): where we are is
        -- asked again too.
        place, misses = nil, 0
        schedule(60)
      else
        schedule(math.min(every, 600))
      end
    end
  end)
end

function p.init(cfg)
  city = tostring(cfg.city or ""):match("^%s*(.-)%s*$")
  unit = cfg.unit == "f" and "f" or "c"
  every = math.min(math.max(tonumber(cfg.interval) or 30, 15), 180) * 60
  w = words[jantar.lang()] or words.en
  auto = city:lower() == "auto"
  if city == "" then
    problem = "nocity"
  else
    geocode()
  end
end

function p.click(button)
  if button == "left" and city ~= "" then
    generation = generation + 1
    forecast()
  end
end

function p.view(where)
  if not now then
    if where == "desktop" and problem then
      return { text = "–", icon = "weather-severe-alert", dim = true, lines = { w[problem] } }
    end
    return nil
  end
  local g = group(now.code)
  local icon = GROUPS[g][now.day and 1 or 2]
  if where ~= "desktop" then return { text = degrees(now.temp), icon = icon, dim = problem ~= nil } end
  local lines = { w[g] }
  if now.wind then
    local speed = unit == "f" and "mph" or "km/h"
    lines[#lines + 1] = string.format("%s %d %s", w.wind, math.floor(now.wind + 0.5), speed)
  end
  local t = now.tomorrow
  if t then
    lines[#lines + 1] = string.format("%s: %s, %s / %s", w.tomorrow, w[group(t.code)], degrees(t.high), degrees(t.low))
  end
  if problem then lines[#lines + 1] = w[problem] end
  return {
    title = now.name,
    text = degrees(now.temp) .. (unit == "f" and "F" or "C"),
    icon = icon,
    dim = problem ~= nil,
    lines = lines,
  }
end

return p
