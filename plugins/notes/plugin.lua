-- Sticky notes on the desktop. Each note is a tile of its own (multiple = true): the
-- shell passes the tile's id with every call. A note's text is kept in <id>.txt, the
-- notes' colors in colors.txt, all in the plugin's data folder; the last removed note
-- in removed.txt, so it can be brought back.

local p = {}

local COLORS = {
  yellow = "#f6e27a",
  pink = "#f7b6cf",
  green = "#bfe3a6",
  blue = "#aed4f2",
  orange = "#f8c58f",
}
local ORDER = { "yellow", "pink", "green", "blue", "orange" }

local TEXTS = {
  en = { hint = "Click to write…", old = "This note needs a newer Jantar (0.13 or later).", restore = "Bring back the removed note",
         yellow = "Color: yellow", pink = "Color: pink", green = "Color: green", blue = "Color: blue", orange = "Color: orange" },
  pl = { hint = "Kliknij, żeby pisać…", old = "Ta karteczka wymaga nowszego Jantara (0.13 lub nowszego).", restore = "Przywróć usuniętą karteczkę",
         yellow = "Kolor: żółty", pink = "Kolor: różowy", green = "Kolor: zielony", blue = "Kolor: niebieski", orange = "Kolor: pomarańczowy" },
  de = { hint = "Klicken zum Schreiben…", old = "Diese Notiz braucht ein neueres Jantar (0.13 oder neuer).", restore = "Entfernte Notiz zurückholen",
         yellow = "Farbe: Gelb", pink = "Farbe: Rosa", green = "Farbe: Grün", blue = "Farbe: Blau", orange = "Farbe: Orange" },
  es = { hint = "Haz clic para escribir…", old = "Esta nota necesita un Jantar más reciente (0.13 o posterior).", restore = "Recuperar la nota eliminada",
         yellow = "Color: amarillo", pink = "Color: rosa", green = "Color: verde", blue = "Color: azul", orange = "Color: naranja" },
  lt = { hint = "Spustelėkite ir rašykite…", old = "Šiam lapeliui reikia naujesnio Jantar (0.13 ar naujesnio).", restore = "Grąžinti pašalintą lapelį",
         yellow = "Spalva: geltona", pink = "Spalva: rožinė", green = "Spalva: žalia", blue = "Spalva: mėlyna", orange = "Spalva: oranžinė" },
  lv = { hint = "Noklikšķiniet, lai rakstītu…", old = "Šai piezīmei vajag jaunāku Jantar (0.13 vai jaunāku).", restore = "Atgūt noņemto piezīmi",
         yellow = "Krāsa: dzeltena", pink = "Krāsa: rozā", green = "Krāsa: zaļa", blue = "Krāsa: zila", orange = "Krāsa: oranža" },
  et = { hint = "Klõpsa, et kirjutada…", old = "See märge vajab uuemat Jantarit (0.13 või uuem).", restore = "Too eemaldatud märge tagasi",
         yellow = "Värv: kollane", pink = "Värv: roosa", green = "Värv: roheline", blue = "Värv: sinine", orange = "Värv: oranž" },
  nb = { hint = "Klikk for å skrive…", old = "Denne lappen trenger en nyere Jantar (0.13 eller nyere).", restore = "Hent tilbake den fjernede lappen",
         yellow = "Farge: gul", pink = "Farge: rosa", green = "Farge: grønn", blue = "Farge: blå", orange = "Farge: oransje" },
  fr = { hint = "Cliquez pour écrire…", old = "Cette note demande un Jantar plus récent (0.13 ou plus).", restore = "Récupérer la note supprimée",
         yellow = "Couleur : jaune", pink = "Couleur : rose", green = "Couleur : vert", blue = "Couleur : bleu", orange = "Couleur : orange" },
}

local tr = TEXTS.en
local default_color = "yellow"
local bodies = {} -- id -> text, read on first use
local colors -- id -> color name, from colors.txt
local removed -- the last removed note's text, read on first use (false: none)

-- A note's key: its tile id, safe as a file name; "note" for a tile without one.
local function key(id)
  if type(id) ~= "string" or id == "" then return "note" end
  return (id:gsub("[^%w_-]", "_"):sub(1, 48))
end

local function save(name, text)
  local ok, err = jantar.save(name, text)
  if not ok then jantar.log("notes: cannot save " .. name .. ": " .. tostring(err)) end
end

local function load_colors()
  if colors then return end
  colors = {}
  for line in (jantar.load("colors.txt") or ""):gmatch("[^\n]+") do
    local k, c = line:match("^([%w_-]+) (%a+)$")
    if k and COLORS[c] then colors[k] = c end
  end
end

local function save_colors()
  local lines = {}
  for k, c in pairs(colors) do lines[#lines + 1] = k .. " " .. c end
  table.sort(lines)
  save("colors.txt", table.concat(lines, "\n") .. "\n")
end

local function body(k)
  if bodies[k] == nil then bodies[k] = jantar.load(k .. ".txt") or "" end
  return bodies[k]
end

function p.init(cfg)
  tr = TEXTS[jantar.lang()] or TEXTS.en
  if COLORS[cfg.color] then default_color = cfg.color end
end

function p.view(place, id)
  if not jantar.save then
    return { text = "", title = "", lines = { tr.old }, dim = true }
  end
  load_colors()
  local k = key(id)
  local color = colors[k] or default_color
  local text = body(k)
  local menu = {}
  for _, c in ipairs(ORDER) do
    if c ~= color then menu[#menu + 1] = { c, tr[c] } end
  end
  if removed == nil then removed = jantar.load("removed.txt") or false end
  if text == "" and removed then
    menu[#menu + 1] = { "restore", tr.restore }
  end
  return {
    text = "",
    title = false, -- a bare note, no heading
    body = text,
    lines = text == "" and { tr.hint } or nil,
    editable = true,
    background = COLORS[color],
    menu = menu,
  }
end

function p.edited(text, id)
  local k = key(id)
  bodies[k] = text
  if text == "" then
    jantar.delete(k .. ".txt")
  else
    save(k .. ".txt", text)
  end
  load_colors()
  -- A new note keeps the color it was shown in, even if the setting changes later.
  if not colors[k] then
    colors[k] = default_color
    save_colors()
  end
end

function p.menu(choice, id)
  local k = key(id)
  load_colors()
  if COLORS[choice] then
    colors[k] = choice
    save_colors()
  elseif choice == "restore" and body(k) == "" then
    if removed == nil then removed = jantar.load("removed.txt") or false end
    if removed then
      p.edited(removed, id)
      jantar.delete("removed.txt")
      removed = false
    end
  end
end

function p.removed(id)
  local k = key(id)
  local text = body(k)
  if text ~= "" then
    save("removed.txt", text)
    removed = text
  end
  jantar.delete(k .. ".txt")
  bodies[k] = nil
  load_colors()
  if colors[k] then
    colors[k] = nil
    save_colors()
  end
end

return p
