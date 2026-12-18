-- Average exchange rates in Polish złoty from the National Bank of Poland (NBP), table A:
-- https://api.nbp.pl/api/exchangerates/tables/A/last/2/?format=json (no key). The last two
-- tables give the rate and its change since the working day before. A left click refreshes.
-- [plugins.exchange-rates] currencies = "EUR, USD, CHF"   (codes of table A; two on the panel)
--                          interval = 60                  (minutes, 30-1440)
local p = {}
local URL = "https://api.nbp.pl/api/exchangerates/tables/A/last/2/?format=json"
local codes, every = { "EUR", "USD", "CHF" }, 60 * 60
local rates = nil   -- { { code, mid, change } } in the order of `codes`
local table_no, date = nil, nil
local problem = nil -- "offline" or "unknown"
local generation = 0

local words = {
  pl = { table = "Tabela %s z %s", offline = "Brak połączenia z NBP", unknown = "Brak tych walut w tabeli A NBP" },
  en = { table = "Table %s of %s", offline = "Cannot reach NBP", unknown = "No such currencies in NBP's table A" },
  de = { table = "Tabelle %s vom %s", offline = "NBP nicht erreichbar", unknown = "Diese Währungen fehlen in der Tabelle A der NBP" },
  es = { table = "Tabla %s del %s", offline = "No se puede conectar con el NBP", unknown = "Esas monedas no están en la tabla A del NBP" },
  lt = { table = "Lentelė %s, %s", offline = "Nepavyksta prisijungti prie NBP", unknown = "Šių valiutų nėra NBP A lentelėje" },
  lv = { table = "Tabula %s, %s", offline = "Nevar sazināties ar NBP", unknown = "Šo valūtu nav NBP A tabulā" },
  et = { table = "Tabel %s, %s", offline = "NBP-ga ei saa ühendust", unknown = "Neid valuutasid NBP tabelis A pole" },
  nb = { table = "Tabell %s fra %s", offline = "Får ikke kontakt med NBP", unknown = "Disse valutaene finnes ikke i NBPs tabell A" },
  fr = { table = "Table %s du %s", offline = "Impossible de joindre la NBP", unknown = "Ces devises ne figurent pas dans la table A de la NBP" },
}
local w = words.en
local comma = false

local function number(fmt, v)
  local s = string.format(fmt, v)
  if comma then s = s:gsub("%.", ",") end
  return s
end

-- As NBP gives it: 4 decimals, 6 for currencies worth less than 0.1 zł (HUF, JPY...).
local function rate(v)
  return number(v < 0.1 and "%.6f" or "%.4f", v)
end

local function change(d, v)
  local digits = v < 0.1 and 6 or 4
  if math.abs(d) < 0.5 * 10 ^ -digits then return number("%." .. digits .. "f", 0) end
  return number("%+." .. digits .. "f", d)
end

local function short(v)
  return number(v < 1 and "%.4f" or "%.2f", v)
end

local refresh

local function schedule(seconds)
  local mine = generation
  jantar.timer(seconds, function()
    if mine == generation then refresh() end
  end)
end

local function mids(t)
  local m = {}
  for _, r in ipairs(t and t.rates or {}) do
    if type(r.code) == "string" and tonumber(r.mid) then m[r.code] = tonumber(r.mid) end
  end
  return m
end

function refresh()
  generation = generation + 1
  local mine = generation
  jantar.fetch(URL, function(body)
    if mine ~= generation then return end
    local data = body and jantar.json(body)
    local last = type(data) == "table" and data[#data]
    if not (last and last.rates) then
      -- Keep the last rates, try again sooner.
      problem = "offline"
      return schedule(math.min(every, 15 * 60))
    end
    local now, before = mids(last), mids(#data > 1 and data[#data - 1] or nil)
    local list = {}
    for _, code in ipairs(codes) do
      local mid = now[code]
      if mid then list[#list + 1] = { code = code, mid = mid, change = before[code] and mid - before[code] } end
    end
    table_no, date = last.no, last.effectiveDate
    if #list > 0 then
      rates, problem = list, nil
    else
      rates, problem = nil, "unknown"
    end
    schedule(every)
  end)
end

function p.init(cfg)
  codes = {}
  for code in tostring(cfg.currencies or ""):upper():gmatch("%a%a%a") do codes[#codes + 1] = code end
  every = math.min(math.max(tonumber(cfg.interval) or 60, 30), 1440) * 60
  local lang = jantar.lang()
  w = words[lang] or words.en
  comma = lang ~= "en"
  if #codes == 0 then
    problem = "unknown"
    return
  end
  refresh()
end

function p.click(button)
  if button == "left" and #codes > 0 then refresh() end
end

function p.view(place)
  if not rates then
    if place == "desktop" and problem then return { text = "–", dim = true, lines = { w[problem] } } end
    return nil
  end
  if place == "desktop" then
    local first = rates[1]
    local lines = {}
    for i, r in ipairs(rates) do
      if i > 1 and #lines < 5 then
        lines[#lines + 1] = r.code .. " " .. rate(r.mid) .. (r.change and "  " .. change(r.change, r.mid) or "")
      end
    end
    if first.change then table.insert(lines, 1, first.code .. " " .. change(first.change, first.mid)) end
    lines[#lines + 1] = string.format(w.table, table_no or "?", date or "?")
    if problem then lines[#lines + 1] = w[problem] end
    return { title = "NBP", text = first.code .. " " .. rate(first.mid), dim = problem ~= nil, lines = lines }
  end
  local parts = {}
  for i = 1, math.min(#rates, 2) do parts[i] = rates[i].code .. " " .. short(rates[i].mid) end
  return { text = table.concat(parts, "  "), dim = problem ~= nil }
end

return p
